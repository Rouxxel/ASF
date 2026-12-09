import 'dart:ui';

import 'package:drift/drift.dart' as drift;
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mobile/core/db/app_database.dart' show AppDatabase;
import 'package:mobile/core/db/database_provider.dart';
import 'package:mobile/features/map/data/readings_query.dart';
import 'package:mobile/features/map/domain/db_color_scale.dart';
import 'package:mobile/features/map/domain/heat_cells.dart';
import 'package:mobile/features/map/domain/map_filter.dart';
import 'package:mobile/features/map/domain/map_palette.dart';
import 'package:mobile/features/map/presentation/heatmap_layer.dart';
import 'package:mobile/features/map/presentation/map_providers.dart';
import 'package:mobile/features/map/presentation/spot_markers_layer.dart';
import 'package:mobile/features/sensing/domain/paired_reading.dart';
import 'package:mobile/features/settings/data/settings_repository.dart';
import 'package:mobile/features/spots/data/spot_providers.dart';
import 'package:mobile/features/spots/domain/spot.dart';
import 'package:mobile/features/walk/data/reading_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

PairedReading reading(double lat, double lon, double db, [DateTime? at]) =>
    PairedReading(
      lat: lat,
      lon: lon,
      accuracyM: 5,
      dbAvg: db,
      dbMin: db - 1,
      dbMax: db + 1,
      recordedAt: at ?? DateTime(2026, 1, 1, 12),
    );

HeatmapPainter paintOnce(HeatmapPainter painter, Size size) {
  final recorder = PictureRecorder();
  painter.paint(Canvas(recorder), size);
  recorder.endRecording();
  return painter;
}

HeatmapPainter currentPainter(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find.byKey(const ValueKey('heatmap-layer')),
  );
  return paint.painter! as HeatmapPainter;
}

void main() {
  drift.driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('HeatmapPainter', () {
    testWidgets('draws one circle per aggregated cell, colored by band', (
      tester,
    ) async {
      late MapCamera camera;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: FlutterMap(
            options: const MapOptions(
              initialCenter: LatLng(10, 20),
              initialZoom: 15,
            ),
            children: [
              Builder(
                builder: (context) {
                  camera = MapCamera.of(context);
                  return const SizedBox.shrink();
                },
              ),
            ],
          ),
        ),
      );
      const near = 0.001;
      final cells = HeatCells.aggregate([
        reading(10, 20, 40),
        reading(10, 20, 40),
        reading(10 + near, 20, 70),
        reading(10, 20 + near, 90),
        reading(60, 60, 50), // far outside the viewport
      ], camera.zoom);
      expect(cells, hasLength(4));

      final circles = HeatmapPainter.project(cells, camera);
      expect(circles, hasLength(4));
      final painter = paintOnce(HeatmapPainter(circles), camera.size);
      expect(painter.drawnCount, 3);
      expect(circles.map((c) => c.color), contains(DbBandColors.green));
      expect(circles.map((c) => c.color), contains(DbBandColors.orange));
      expect(circles.map((c) => c.color), contains(DbBandColors.red));
    });

    test('draws nothing without cells', () {
      final painter = paintOnce(
        HeatmapPainter(HeatmapPainter.project(const [], _FakeCamera.camera)),
        const Size(100, 100),
      );
      expect(painter.drawnCount, 0);
    });

    test('colors circles from the given palette', () {
      final levels = [30.0, 50.0, 70.0, 90.0];
      final cells = [
        for (var i = 0; i < levels.length; i++)
          HeatCell(
            centerLat: 0,
            centerLng: i * 0.5,
            avgDb: levels[i],
            count: 1,
          ),
      ];
      final circles = HeatmapPainter.project(
        cells,
        _FakeCamera.camera,
        palette: MapPalette.thermal,
      );
      expect(circles.map((c) => c.color), MapPalette.thermal.colors);
      expect(
        HeatmapPainter.project(cells, _FakeCamera.camera).map((c) => c.color),
        [for (final db in levels) DbColorScale.colorFor(db)],
      );
    });
  });

  group('HeatmapLayer palette', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Spot spot(int id, double db) => Spot(
      id: id,
      title: 'Spot $id',
      latitude: 10,
      longitude: 20,
      dbAvg: db,
      createdAt: DateTime(2026),
    );

    Color markerColor(WidgetTester tester, int id) {
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byKey(ValueKey('spot-marker-$id')),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      return (box.decoration as BoxDecoration).color!;
    }

    testWidgets('dots follow the palette and repaint on change; spot '
        'markers keep DbColorScale', (tester) async {
      final container = ProviderContainer(
        overrides: [
          readingsInBoundsProvider.overrideWith(
            (ref, bounds) async => [
              reading(10, 20, 30),
              reading(10.001, 20, 90),
            ],
          ),
          spotsProvider.overrideWith(
            (ref) => Stream.value([spot(1, 30), spot(2, 90)]),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: FlutterMap(
              options: const MapOptions(
                initialCenter: LatLng(10, 20),
                initialZoom: 15,
              ),
              children: const [HeatmapLayer(), SpotMarkersLayer()],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.runAsync(
        () => container.read(mapPaletteSettingsProvider.future),
      );
      await tester.pump();
      Set<Color> dotColors() =>
          currentPainter(tester).circles.map((c) => c.color).toSet();
      expect(dotColors(), {DbBandColors.green, DbBandColors.red});

      await tester.runAsync(
        () => container
            .read(mapPaletteSettingsProvider.notifier)
            .setPreset(MapPalettePreset.colorblindSafe),
      );
      await tester.pump();
      expect(dotColors(), {
        MapPalette.colorblindSafe.green,
        MapPalette.colorblindSafe.red,
      });
      expect(markerColor(tester, 1), DbBandColors.green);
      expect(markerColor(tester, 2), DbBandColors.red);
    });
  });

  group('readings query', () {
    late AppDatabase database;
    late ReadingRepository repo;

    setUp(() {
      database = AppDatabase.memory();
      repo = ReadingRepository(database);
    });
    tearDown(() => database.close());

    const bounds = ReadingBounds(south: 0, north: 10, west: 0, east: 10);

    test('returns only readings within bounds', () async {
      await repo.insert(reading(5, 5, 50));
      await repo.insert(reading(20, 5, 60));
      await repo.insert(reading(5, -3, 70));
      await repo.insert(reading(10, 10, 45)); // on the edge: inclusive
      final result = await queryReadings(database, bounds);
      expect(result.map((r) => r.dbAvg), [50, 45]);
    });

    test('provider reloads when a reading is saved', () async {
      final container = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(database)],
      );
      addTearDown(container.dispose);
      final sub = container.listen(readingsInBoundsProvider(bounds), (_, _) {});
      addTearDown(sub.close);
      expect(
        await container.read(readingsInBoundsProvider(bounds).future),
        isEmpty,
      );
      await repo.insert(reading(1, 1, 55));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final after = await container.read(
        readingsInBoundsProvider(bounds).future,
      );
      expect(after.map((r) => r.dbAvg), [55]);
    });

    test(
      'provider reloads on every saved reading, not only the first',
      () async {
        final container = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(database),
            readingsReloadIntervalProvider.overrideWithValue(Duration.zero),
          ],
        );
        addTearDown(container.dispose);
        final sub = container.listen(
          readingsInBoundsProvider(bounds),
          (_, _) {},
        );
        addTearDown(sub.close);
        expect(
          await container.read(readingsInBoundsProvider(bounds).future),
          isEmpty,
        );
        await repo.insert(reading(1, 1, 55));
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(
          (await container.read(readingsInBoundsProvider(bounds).future))
              .map((r) => r.dbAvg),
          [55],
        );
        await repo.insert(reading(2, 2, 65));
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(
          (await container.read(readingsInBoundsProvider(bounds).future))
              .map((r) => r.dbAvg),
          [55, 65],
        );
      },
    );

    test('reloads are throttled but the last write is delivered', () async {
      const interval = Duration(milliseconds: 300);
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(database),
          readingsReloadIntervalProvider.overrideWithValue(interval),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(readingsInBoundsProvider(bounds), (_, _) {});
      addTearDown(sub.close);
      Future<List<double>> current() async => [
        for (final r in await container.read(
          readingsInBoundsProvider(bounds).future,
        ))
          r.dbAvg,
      ];
      expect(await current(), isEmpty);

      // The first write after a quiet period reloads at once.
      await repo.insert(reading(1, 1, 55));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(await current(), [55]);

      // Writes inside the interval wait for its end, then reload once.
      await repo.insert(reading(2, 2, 65));
      await repo.insert(reading(3, 3, 75));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(await current(), [55]);
      await Future<void>.delayed(interval);
      expect(await current(), [55, 65, 75]);
    });

    test('applies a MapFilter in the same place', () async {
      await repo.insert(reading(5, 5, 50));
      await repo.insert(reading(6, 6, 80));
      final result = await queryReadings(
        database,
        bounds,
        filter: MapFilter(maxDb: 60),
      );
      expect(result.map((r) => r.dbAvg), [50]);
    });

    test('viewport bounds are padded and snapped outward', () {
      final viewport = LatLngBounds(
        const LatLng(10.001, 20.001),
        const LatLng(10.002, 20.002),
      );
      final a = ReadingBounds.forViewport(viewport, 15);
      expect(a.south, lessThan(10.001));
      expect(a.north, greaterThan(10.002));
      expect(a.west, lessThan(20.001));
      expect(a.east, greaterThan(20.002));
      final moved = LatLngBounds(
        const LatLng(10.0011, 20.0011),
        const LatLng(10.0021, 20.0021),
      );
      expect(ReadingBounds.forViewport(moved, 15), a);
    });
  });

  group('HeatmapLayer', () {
    late AppDatabase database;

    setUp(() => database = AppDatabase.memory());
    tearDown(() => database.close());

    Future<void> pumpLayer(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(database)],
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: FlutterMap(
              options: const MapOptions(
                initialCenter: LatLng(10, 20),
                initialZoom: 15,
              ),
              children: [
                TileLayer(
                  urlTemplate: osmTileUrlTemplate,
                  tileProvider: BlankTileProvider(),
                ),
                const HeatmapLayer(),
              ],
            ),
          ),
        ),
      );
    }

    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      await tester.pump();
    }

    testWidgets('shows stored readings and updates on new readings', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final repo = ReadingRepository(database);
        await repo.insert(reading(10, 20, 50));
        await repo.insert(reading(10.001, 20, 85));
      });
      await pumpLayer(tester);
      await settle(tester);
      expect(currentPainter(tester).circles, hasLength(2));

      await tester.runAsync(
        () => ReadingRepository(database).insert(reading(10, 20.001, 30)),
      );
      await settle(tester);
      expect(currentPainter(tester).circles, hasLength(3));

      // A second write without moving the camera must also show up once the
      // reload interval has passed.
      await tester.runAsync(
        () => ReadingRepository(database).insert(reading(10.001, 20.001, 60)),
      );
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(currentPainter(tester).circles, hasLength(4));

      // Drift schedules a zero-duration timer when a stream is cancelled;
      // dispose the tree and let it fire before the test ends.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 10));
    });
  });
}

/// Minimal camera for projecting an empty cell list.
abstract final class _FakeCamera {
  static final MapCamera camera = MapCamera(
    crs: const Epsg3857(),
    center: const LatLng(0, 0),
    zoom: 3,
    rotation: 0,
    nonRotatedSize: const Size(100, 100),
    size: const Size(100, 100),
  );
}
