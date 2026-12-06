import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/db/app_database.dart' as db;
import 'package:mobile/core/services/app_paths.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/motion.dart';
import 'package:mobile/core/theme/widgets/aero_lcd_display.dart';
import 'package:mobile/core/theme/widgets/aero_top_bar.dart';
import 'package:mobile/features/spots/data/spot_providers.dart';
import 'package:mobile/features/spots/data/spot_repository.dart';
import 'package:mobile/features/spots/domain/spot.dart';
import 'package:mobile/features/spots/domain/spot_tag.dart';
import 'package:mobile/features/spots/presentation/spot_detail_screen.dart';

void main() {
  late db.AppDatabase database;
  late Directory tmp;
  late SpotRepository repo;

  setUp(() async {
    database = db.AppDatabase.memory();
    tmp = await Directory.systemTemp.createTemp('spot_detail_test');
    repo = SpotRepository(database, AppPaths(tmp.path));
  });

  tearDown(() async {
    await database.close();
    await tmp.delete(recursive: true);
  });

  Spot spot({String? glb, String? photo}) => Spot(
    title: 'Quiet corner',
    tag: SpotTag.study,
    notes: 'Near the window',
    latitude: 1,
    longitude: 2,
    dbAvg: 41.2,
    glbPath: glb,
    photoPath: photo,
    createdAt: DateTime(2025, 3, 4, 5, 6),
  );

  Future<void> pump(
    WidgetTester tester,
    String id, {
    List<String>? visited,
    double textScale = 1,
  }) async {
    final router = GoRouter(
      initialLocation: '/start',
      routes: [
        GoRoute(
          path: '/start',
          builder: (_, _) => Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => context.push('/spot/$id'),
                child: const Text('open'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/spot/:id',
          builder: (_, state) =>
              SpotDetailScreen(id: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/viewer/:spotId',
          builder: (_, state) {
            visited?.add(state.pathParameters['spotId']!);
            return const Scaffold(body: Text('viewer page'));
          },
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          spotRepositoryProvider.overrideWith((ref) async => repo),
          appPathsProvider.overrideWith((ref) async => AppPaths(tmp.path)),
          aeroMotionEnabledProvider.overrideWithValue(false),
        ],
        child: MaterialApp.router(
          theme: asfTheme(),
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('hides View 3D when there is no GLB', (tester) async {
    final saved = (await tester.runAsync(() => repo.create(spot())))!;
    await pump(tester, '${saved.id}');
    await settle(tester);
    expect(find.text('Near the window'), findsOneWidget);
    expect(find.text('41.2'), findsOneWidget);
    expect(find.bySemanticsLabel('AVG NOISE 41.2 dB'), findsOneWidget);
    expect(find.byType(AeroLcdDisplay), findsOneWidget);
    expect(find.text('Study'), findsOneWidget);
    expect(find.text('View 3D'), findsNothing);
  });

  testWidgets('shows View 3D and opens the viewer when a GLB exists', (
    tester,
  ) async {
    final saved = (await tester.runAsync(
      () => repo.create(spot(glb: 'models/a.glb')),
    ))!;
    final visited = <String>[];
    await pump(tester, '${saved.id}', visited: visited);
    await settle(tester);
    expect(find.text('View 3D'), findsOneWidget);
    await tester.tap(find.text('View 3D'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('viewer page'), findsOneWidget);
    expect(visited, ['${saved.id}']);
  });

  testWidgets('shows a not-found state for an invalid or missing id', (
    tester,
  ) async {
    await pump(tester, 'abc');
    expect(find.text('Spot not found'), findsOneWidget);
  });

  testWidgets('shows a not-found state for a missing spot', (tester) async {
    await pump(tester, '999');
    await settle(tester);
    expect(find.text('Spot not found'), findsOneWidget);
  });

  testWidgets('edit persists changes', (tester) async {
    final saved = (await tester.runAsync(() => repo.create(spot())))!;
    await pump(tester, '${saved.id}');
    await settle(tester);
    await tester.tap(find.byKey(SpotDetailScreen.editKey));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.enterText(find.widgetWithText(TextField, 'Title'), 'New name');
    await tester.enterText(find.widgetWithText(TextField, 'Tag'), 'Library');
    await tester.enterText(find.widgetWithText(TextField, 'Notes'), 'Loud fan');
    await tester.tap(find.text('Save'));
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);

    final stored = (await tester.runAsync(() => repo.getById(saved.id!)))!;
    expect(stored.title, 'New name');
    expect(stored.tag, const SpotTag('Library'));
    expect(stored.notes, 'Loud fan');
    expect(find.text('Loud fan'), findsOneWidget);
  });

  testWidgets('delete asks for confirmation, removes the spot and pops', (
    tester,
  ) async {
    final saved = (await tester.runAsync(() => repo.create(spot())))!;
    await pump(tester, '${saved.id}');
    await settle(tester);

    await tester.tap(find.byKey(SpotDetailScreen.deleteKey));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(await tester.runAsync(() => repo.getById(saved.id!)), isNotNull);

    await tester.tap(find.byKey(SpotDetailScreen.deleteKey));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Delete'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);

    expect(await tester.runAsync(() => repo.getById(saved.id!)), isNull);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('uses the Aero header with the spot title and a back key', (
    tester,
  ) async {
    final saved = (await tester.runAsync(() => repo.create(spot())))!;
    await pump(tester, '${saved.id}');
    await settle(tester);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(AeroTopBar), findsOneWidget);
    expect(find.text('QUIET CORNER'), findsOneWidget);
    expect(find.byKey(SpotDetailScreen.editKey), findsOneWidget);
    expect(find.byKey(SpotDetailScreen.deleteKey), findsOneWidget);

    await tester.tap(find.byKey(AeroTopBar.backKeyKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('not-found state uses the Aero header', (tester) async {
    await pump(tester, 'abc');
    expect(find.byType(AppBar), findsNothing);
    expect(find.text('SPOT'), findsOneWidget);
  });

  for (final size in const [Size(320, 640), Size(640, 320)]) {
    testWidgets('no overflow at ${size.width.toInt()}x${size.height.toInt()} '
        'with 1.3x text', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final saved = (await tester.runAsync(
        () =>
            repo.create(spot(glb: 'models/a.glb', photo: 'photos/missing.jpg')),
      ))!;
      await pump(tester, '${saved.id}', textScale: 1.3);
      await settle(tester);
      expect(find.text('View 3D'), findsOneWidget);
      expect(find.text('41.2'), findsOneWidget);
      expect(find.text('Photo unavailable'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.byKey(SpotDetailScreen.editKey));
      await tester.pump();
      await tester.tap(find.byKey(SpotDetailScreen.editKey));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Edit spot'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 500));

      await tester.ensureVisible(find.byKey(SpotDetailScreen.deleteKey));
      await tester.pump();
      await tester.tap(find.byKey(SpotDetailScreen.deleteKey));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Delete spot?'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
