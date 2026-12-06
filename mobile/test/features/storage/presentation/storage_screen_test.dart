import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/db/app_database.dart' as db;
import 'package:mobile/core/services/app_paths.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/motion.dart';
import 'package:mobile/core/theme/widgets/aero_background.dart';
import 'package:mobile/core/theme/widgets/aero_capacity_bar.dart';
import 'package:mobile/core/theme/widgets/aero_hardware_key.dart';
import 'package:mobile/core/theme/widgets/aero_top_bar.dart';
import 'package:mobile/features/settings/data/settings_repository.dart';
import 'package:mobile/features/spots/data/spot_providers.dart';
import 'package:mobile/features/spots/data/spot_repository.dart';
import 'package:mobile/features/spots/domain/spot.dart';
import 'package:mobile/features/storage/data/storage_actions.dart';
import 'package:mobile/features/storage/data/storage_usage.dart';
import 'package:mobile/features/storage/presentation/storage_screen.dart';
import 'package:mobile/features/walk/presentation/walk_controller.dart';
import 'package:path/path.dart' as p;

class _FixedThreshold extends StorageThresholdNotifier {
  _FixedThreshold(this.value);
  final int value;
  @override
  Future<int> build() async => value;
}

class _ActiveWalk extends WalkController {
  @override
  WalkState build() => const WalkState(status: WalkStatus.running);
}

/// Records calls instead of deleting anything.
class _RecordingActions implements StorageActions {
  final List<String> calls = [];

  @override
  Future<void> deleteWalkData() async => calls.add('walks');

  @override
  Future<void> deleteScans() async => calls.add('scans');

  @override
  Future<void> deleteAllData() async => calls.add('all');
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

  Future<void> writeFile(WidgetTester tester, String relative, int bytes) {
    return tester.runAsync(() async {
      final file = File(p.join(tmp.path, relative));
      await file.parent.create(recursive: true);
      await file.writeAsBytes(List.filled(bytes, 1));
    });
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pump(
    WidgetTester tester,
    int threshold, {
    bool liveCounts = false,
    StorageActions? actions,
    bool walkActive = false,
  }) async {
    final container = ProviderContainer(
      overrides: [
        spotRepositoryProvider.overrideWith((ref) async => repo),
        appPathsProvider.overrideWith((ref) async => AppPaths(tmp.path)),
        storageUsageProvider.overrideWith((ref) async {
          final spots = await ref.watch(spotsProvider.future);
          return calculateStorageUsage(
            spots,
            AppPaths(tmp.path),
            counts: liveCounts
                ? await countWalkData(database)
                : const WalkDataCounts(walks: 3, readings: 120),
          );
        }),
        storageActionsProvider.overrideWith(
          (ref) async =>
              actions ?? StorageActions(database, AppPaths(tmp.path)),
        ),
        if (walkActive) walkControllerProvider.overrideWith(_ActiveWalk.new),
        storageThresholdBytesProvider.overrideWith(
          () => _FixedThreshold(threshold),
        ),
        aeroMotionEnabledProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: asfTheme(), home: const StorageScreen()),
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

  testWidgets('shows all four categories and the total', (tester) async {
    await seed(tester, 2048);
    await writeFile(tester, 'asf.sqlite', 3 * 1024);
    await writeFile(tester, 'asf.sqlite-wal', 1024);
    await writeFile(tester, 'tile_cache/a/tile1', 5 * 1024);
    await pump(tester, 1024 * 1024);

    String size(String key) {
      final row = find.byKey(Key(key));
      expect(row, findsOneWidget);
      return find
          .descendant(of: row, matching: find.byType(Text))
          .evaluate()
          .map((e) => (e.widget as Text).data)
          .last!;
    }

    expect(find.text('3D scans'), findsOneWidget);
    expect(find.text('Photos'), findsOneWidget);
    expect(find.text('Walk data (sound levels and GPS)'), findsOneWidget);
    expect(find.text('3 walks \u00B7 120 readings'), findsOneWidget);
    expect(find.text('Map tile cache'), findsOneWidget);
    expect(size('storage_scans'), '2.0 KB');
    expect(size('storage_photos'), '0 B');
    expect(size('storage_walk_data'), '4.0 KB');
    expect(size('storage_tile_cache'), '5.0 KB');
    expect(size('storage_breakdown_total'), '11.0 KB');
    expect(find.text('11.0 KB of 1.0 MB'), findsOneWidget);
  });

  testWidgets('warning counts walk data and tile cache in the total', (
    tester,
  ) async {
    await writeFile(tester, 'asf.sqlite', 1500);
    await writeFile(tester, 'tile_cache/t', 1000);
    await pump(tester, 2048);
    expect(find.text('No scans stored.'), findsOneWidget);
    expect(find.byKey(const Key('storage_warning')), findsOneWidget);
  });

  testWidgets('no warning when walk data and tile cache fit the threshold', (
    tester,
  ) async {
    await writeFile(tester, 'asf.sqlite', 1500);
    await writeFile(tester, 'tile_cache/t', 1000);
    await pump(tester, 4096);
    expect(find.byKey(const Key('storage_warning')), findsNothing);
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

  testWidgets('uses the hardware header bar instead of an AppBar', (
    tester,
  ) async {
    await seed(tester, 2048);
    await pump(tester, 1024);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(AeroTopBar), findsOneWidget);
    expect(find.text('STORAGE'), findsOneWidget);
    expect(find.byType(AeroBackground), findsOneWidget);
    expect(find.byType(AeroCapacityBar), findsOneWidget);
    expect(find.text('OVER LIMIT'), findsOneWidget);
  });

  Future<void> seedWalk(WidgetTester tester) {
    return tester.runAsync(() async {
      final walk = await database
          .into(database.walkSessions)
          .insert(
            db.WalkSessionsCompanion.insert(startedAt: DateTime(2025, 1, 1)),
          );
      for (var i = 0; i < 2; i++) {
        await database
            .into(database.soundReadings)
            .insert(
              db.SoundReadingsCompanion.insert(
                sessionId: Value(walk),
                latitude: 1,
                longitude: 2,
                accuracyM: 5,
                dbAvg: 50,
                dbMin: 40,
                dbMax: 60,
                recordedAt: DateTime(2025, 1, 1, 10, i),
              ),
            );
      }
    });
  }

  Future<void> tapDataKey(WidgetTester tester, String key) async {
    await tester.scrollUntilVisible(find.byKey(Key(key)), 100);
    await tester.pump();
    await tester.tap(find.byKey(Key(key)));
  }

  Future<int> walkCount(WidgetTester tester) async => (await tester.runAsync(
    () async => (await database.select(database.walkSessions).get()).length,
  ))!;

  AeroHardwareKey exportKey(WidgetTester tester) =>
      tester.widget<AeroHardwareKey>(find.byKey(const Key('storage_export')));

  testWidgets('DATA section shows the three delete keys', (tester) async {
    await pump(tester, 1024 * 1024);
    await tester.scrollUntilVisible(
      find.byKey(const Key('storage_data_section')),
      100,
    );
    await tester.pump();
    expect(find.text('DATA'), findsOneWidget);
    expect(find.byKey(const Key('storage_data_section')), findsOneWidget);
    expect(find.text('DELETE WALKS'), findsOneWidget);
    expect(find.text('DELETE SCANS'), findsOneWidget);
    expect(find.text('DELETE ALL'), findsOneWidget);
  });

  for (final (key, title, call) in const [
    ('storage_delete_walks', 'Delete walk data?', 'walks'),
    ('storage_delete_scans', 'Delete all 3D scans?', 'scans'),
    ('storage_delete_all', 'Delete all data?', 'all'),
  ]) {
    testWidgets('$call: cancel does nothing, confirm runs the action', (
      tester,
    ) async {
      final actions = _RecordingActions();
      await pump(tester, 1024 * 1024, actions: actions);

      await tapDataKey(tester, key);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(title), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 300));
      await settle(tester);
      expect(find.text(title), findsNothing);
      expect(actions.calls, isEmpty);

      await tapDataKey(tester, key);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Delete'));
      await tester.pump(const Duration(milliseconds: 300));
      await settle(tester);
      expect(actions.calls, [call]);
    });
  }

  testWidgets('walk dialog states the walk and reading counts', (tester) async {
    await seedWalk(tester);
    await pump(tester, 1024 * 1024, liveCounts: true);
    await tapDataKey(tester, 'storage_delete_walks');
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.textContaining('All 1 walk and 2 sound readings'),
      findsOneWidget,
    );
  });

  testWidgets('cancel keeps the walk data and the numbers', (tester) async {
    await seedWalk(tester);
    await pump(tester, 1024 * 1024, liveCounts: true);
    expect(find.text('1 walk \u00B7 2 readings'), findsOneWidget);

    await tapDataKey(tester, 'storage_delete_walks');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);

    expect(await walkCount(tester), 1);
    expect(find.text('1 walk \u00B7 2 readings'), findsOneWidget);
  });

  testWidgets('confirming delete walks clears the data and updates usage', (
    tester,
  ) async {
    await seedWalk(tester);
    await pump(tester, 1024 * 1024, liveCounts: true);

    await tapDataKey(tester, 'storage_delete_walks');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Delete'));
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);

    expect(await walkCount(tester), 0);
    expect(find.text('0 walks \u00B7 0 readings'), findsOneWidget);
    expect(find.text('Walk data deleted'), findsOneWidget);
  });

  testWidgets('confirming delete scans removes the scan list entries', (
    tester,
  ) async {
    final spot = await seed(tester, 2048);
    await pump(tester, 1024 * 1024);
    expect(find.text('Library'), findsOneWidget);

    await tapDataKey(tester, 'storage_delete_scans');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Delete'));
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);

    final after = (await tester.runAsync(() => repo.getById(spot.id!)))!;
    expect(after.glbPath, isNull);
    expect(find.text('No scans stored.'), findsOneWidget);
    expect(find.text('3D scans deleted'), findsOneWidget);
  });

  testWidgets('confirming delete all removes spots and walk data', (
    tester,
  ) async {
    final spot = await seed(tester, 2048);
    await seedWalk(tester);
    await pump(tester, 1024 * 1024, liveCounts: true);

    await tapDataKey(tester, 'storage_delete_all');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Delete'));
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);

    expect(await tester.runAsync(() => repo.getById(spot.id!)), isNull);
    expect(await walkCount(tester), 0);
    expect(File('${tmp.path}/scan.glb').existsSync(), isFalse);
    expect(find.text('0 walks \u00B7 0 readings'), findsOneWidget);
    expect(find.text('No scans stored.'), findsOneWidget);

    // Nothing is left, so the export key is disabled with a hint.
    await tester.scrollUntilVisible(
      find.byKey(const Key('storage_export')),
      100,
    );
    expect(exportKey(tester).onPressed, isNull);
    expect(find.text('Nothing to export'), findsOneWidget);
  });

  testWidgets('EXPORT DATA is enabled while any data exists', (tester) async {
    await pump(tester, 1024 * 1024);
    await tester.scrollUntilVisible(
      find.byKey(const Key('storage_export')),
      100,
    );
    expect(exportKey(tester).onPressed, isNotNull);
    expect(find.byKey(const Key('storage_export_hint')), findsNothing);
  });

  test('hasExportableData counts walks, readings, spots and files', () {
    const spot = SpotStorageUsage(
      spotId: 1,
      title: 'A',
      glbBytes: 0,
      photoBytes: 0,
    );
    expect(hasExportableData(const StorageUsage([])), isFalse);
    expect(
      hasExportableData(const StorageUsage([], walkDataBytes: 40960)),
      isFalse,
    );
    expect(hasExportableData(const StorageUsage([], walkCount: 1)), isTrue);
    expect(hasExportableData(const StorageUsage([], readingCount: 1)), isTrue);
    expect(hasExportableData(const StorageUsage([spot])), isTrue);
  });

  for (final key in const ['storage_delete_walks', 'storage_delete_all']) {
    testWidgets('$key is blocked while a walk is active', (tester) async {
      final actions = _RecordingActions();
      await pump(tester, 1024 * 1024, actions: actions, walkActive: true);

      await tapDataKey(tester, key);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(walkActiveMessage), findsOneWidget);
      expect(find.text('Delete'), findsNothing);
      expect(actions.calls, isEmpty);
    });
  }

  testWidgets('delete scans still works while a walk is active', (
    tester,
  ) async {
    final actions = _RecordingActions();
    await pump(tester, 1024 * 1024, actions: actions, walkActive: true);

    await tapDataKey(tester, 'storage_delete_scans');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Delete'));
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);
    expect(actions.calls, ['scans']);
  });

  for (final size in const [Size(320, 640), Size(640, 320)]) {
    testWidgets('no overflow at ${size.width.toInt()}x${size.height.toInt()} '
        'with 1.3x text', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final spot = (await tester.runAsync(() async {
        final file = File('${tmp.path}/scan.glb');
        await file.writeAsBytes(List.filled(3 * 1024 * 1024, 1));
        return repo.create(
          Spot(
            title: 'A very long scan title for the old library reading room',
            latitude: 1,
            longitude: 2,
            glbPath: 'scan.glb',
            glbSizeBytes: 3 * 1024 * 1024,
            createdAt: DateTime(2025, 1, 1),
          ),
        );
      }))!;
      await pump(tester, 1024 * 1024);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('storage_warning')), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(Key('delete_scan_${spot.id}')),
        100,
      );
      await tester.pump();
      await tester.tap(find.byKey(Key('delete_scan_${spot.id}')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Delete scan?'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);

      for (final key in const [
        'storage_delete_walks',
        'storage_delete_scans',
        'storage_delete_all',
      ]) {
        await tapDataKey(tester, key);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Delete'), findsOneWidget, reason: key);
        expect(tester.takeException(), isNull, reason: key);
        await tester.tap(find.text('Cancel'));
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in const [Size(320, 640), Size(640, 320)]) {
    testWidgets('empty state with disabled export fits '
        '${size.width.toInt()}x${size.height.toInt()} with 1.3x text', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await pump(tester, 1024 * 1024, liveCounts: true);
      await tester.scrollUntilVisible(
        find.byKey(const Key('storage_export_hint')),
        100,
      );
      await tester.pump();
      expect(find.text('Nothing to export'), findsOneWidget);
      expect(exportKey(tester).onPressed, isNull);
      expect(tester.takeException(), isNull);
    });
  }
}
