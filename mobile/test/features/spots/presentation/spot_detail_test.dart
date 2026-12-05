import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/db/app_database.dart' as db;
import 'package:mobile/core/services/app_paths.dart';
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

  Spot spot({String? glb}) => Spot(
    title: 'Quiet corner',
    tag: SpotTag.study,
    notes: 'Near the window',
    latitude: 1,
    longitude: 2,
    dbAvg: 41.2,
    glbPath: glb,
    createdAt: DateTime(2025, 3, 4, 5, 6),
  );

  Future<void> pump(
    WidgetTester tester,
    String id, {
    List<String>? visited,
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
        overrides: [spotRepositoryProvider.overrideWith((ref) async => repo)],
        child: MaterialApp.router(routerConfig: router),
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
    expect(find.text('41.2 dB'), findsOneWidget);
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
    await tester.tap(find.byTooltip('Edit'));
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

    await tester.tap(find.byTooltip('Delete'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(await tester.runAsync(() => repo.getById(saved.id!)), isNotNull);

    await tester.tap(find.byTooltip('Delete'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Delete'));
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);

    expect(await tester.runAsync(() => repo.getById(saved.id!)), isNull);
    expect(find.text('open'), findsOneWidget);
  });
}
