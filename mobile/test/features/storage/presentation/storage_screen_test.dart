import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/db/app_database.dart' as db;
import 'package:mobile/core/services/app_paths.dart';
import 'package:mobile/features/settings/data/settings_repository.dart';
import 'package:mobile/features/spots/data/spot_providers.dart';
import 'package:mobile/features/spots/data/spot_repository.dart';
import 'package:mobile/features/spots/domain/spot.dart';
import 'package:mobile/features/storage/presentation/storage_screen.dart';

class _FixedThreshold extends StorageThresholdNotifier {
  _FixedThreshold(this.value);
  final int value;
  @override
  Future<int> build() async => value;
}

void main() {
  late db.AppDatabase database;
  late Directory tmp;
  late SpotRepository repo;

  setUp(() async {
    database = db.AppDatabase.memory();
    tmp = await Directory.systemTemp.createTemp('storage_screen_test');
    repo = SpotRepository(database, AppPaths(tmp.path));
  });

  tearDown(() async {
    await database.close();
    await tmp.delete(recursive: true);
  });

  Future<Spot> seed(WidgetTester tester, int glbBytes) async {
    return (await tester.runAsync(() async {
      final file = File('${tmp.path}/scan.glb');
      await file.writeAsBytes(List.filled(glbBytes, 1));
      return repo.create(
        Spot(
          title: 'Library',
          latitude: 1,
          longitude: 2,
          glbPath: 'scan.glb',
          glbSizeBytes: glbBytes,
          createdAt: DateTime(2025, 1, 1),
        ),
      );
    }))!;
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pump(WidgetTester tester, int threshold) async {
    final container = ProviderContainer(
      overrides: [
        spotRepositoryProvider.overrideWith((ref) async => repo),
        appPathsProvider.overrideWith((ref) async => AppPaths(tmp.path)),
        storageThresholdBytesProvider.overrideWith(
          () => _FixedThreshold(threshold),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: StorageScreen()),
      ),
    );
    await settle(tester);
  }

  testWidgets('shows warning when usage exceeds the threshold', (tester) async {
    await seed(tester, 2048);
    await pump(tester, 1024);
    expect(find.byKey(const Key('storage_warning')), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('2.0 KB'), findsWidgets);
  });

  testWidgets('hides warning when usage is within the threshold', (
    tester,
  ) async {
    await seed(tester, 2048);
    await pump(tester, 1024 * 1024);
    expect(find.byKey(const Key('storage_warning')), findsNothing);
    expect(find.text('Library'), findsOneWidget);
  });

  testWidgets('delete removes the file and clears fields, keeping the spot', (
    tester,
  ) async {
    final spot = await seed(tester, 2048);
    await pump(tester, 1024 * 1024);

    await tester.tap(find.byKey(Key('delete_scan_${spot.id}')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Delete scan?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);

    final after = (await tester.runAsync(() => repo.getById(spot.id!)))!;
    expect(after.title, 'Library');
    expect(after.glbPath, isNull);
    expect(after.glbSizeBytes, isNull);
    expect(File('${tmp.path}/scan.glb').existsSync(), isFalse);
    expect(find.text('No scans stored.'), findsOneWidget);
  });

  testWidgets('cancelling the dialog keeps the scan', (tester) async {
    final spot = await seed(tester, 2048);
    await pump(tester, 1024 * 1024);

    await tester.tap(find.byKey(Key('delete_scan_${spot.id}')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 300));

    final after = (await tester.runAsync(() => repo.getById(spot.id!)))!;
    expect(after.glbPath, 'scan.glb');
    expect(File('${tmp.path}/scan.glb').existsSync(), isTrue);
  });
}
