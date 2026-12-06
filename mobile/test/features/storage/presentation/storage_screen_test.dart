import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/db/app_database.dart' as db;
import 'package:mobile/core/services/app_paths.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/motion.dart';
import 'package:mobile/core/theme/widgets/aero_background.dart';
import 'package:mobile/core/theme/widgets/aero_capacity_bar.dart';
import 'package:mobile/core/theme/widgets/aero_top_bar.dart';
import 'package:mobile/features/settings/data/settings_repository.dart';
import 'package:mobile/features/spots/data/spot_providers.dart';
import 'package:mobile/features/spots/data/spot_repository.dart';
import 'package:mobile/features/spots/domain/spot.dart';
import 'package:mobile/features/storage/data/storage_usage.dart';
import 'package:mobile/features/storage/presentation/storage_screen.dart';
import 'package:path/path.dart' as p;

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

  Future<void> pump(WidgetTester tester, int threshold) async {
    final container = ProviderContainer(
      overrides: [
        spotRepositoryProvider.overrideWith((ref) async => repo),
        appPathsProvider.overrideWith((ref) async => AppPaths(tmp.path)),
        storageUsageProvider.overrideWith((ref) async {
          final spots = await ref.watch(spotsProvider.future);
          return calculateStorageUsage(
            spots,
            AppPaths(tmp.path),
            counts: const WalkDataCounts(walks: 3, readings: 120),
          );
        }),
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
    });
  }
}
