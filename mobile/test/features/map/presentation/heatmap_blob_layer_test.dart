import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' as drift;
import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mobile/core/db/app_database.dart';
import 'package:mobile/core/db/database_provider.dart';
import 'package:mobile/features/map/data/readings_query.dart';
import 'package:mobile/features/map/domain/db_color_scale.dart';
import 'package:mobile/features/map/domain/heat_cells.dart';
import 'package:mobile/features/map/domain/map_filter.dart';
import 'package:mobile/features/map/domain/map_palette.dart';
import 'package:mobile/features/map/presentation/filter_providers.dart';
import 'package:mobile/features/map/presentation/heatmap_blob_layer.dart';
import 'package:mobile/features/sensing/domain/paired_reading.dart';
import 'package:mobile/features/settings/data/settings_repository.dart';
import 'package:mobile/features/walk/data/reading_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

const center = LatLng(52.52, 13.405);
const viewSize = Size(400, 800);

MapCamera cameraAt(double zoom, {LatLng at = center}) => MapCamera(
  crs: const Epsg3857(),
  center: at,
  zoom: zoom,
  rotation: 0,
  nonRotatedSize: viewSize,
  size: viewSize,
);

HeatCell cell(double lat, double lng, double db) =>
    HeatCell(centerLat: lat, centerLng: lng, avgDb: db, count: 1);

PairedReading reading(double lat, double lon, double db) => PairedReading(
  lat: lat,
  lon: lon,
  accuracyM: 5,
  dbAvg: db,
  dbMin: db - 1,
  dbMax: db + 1,
  recordedAt: DateTime(2026, 1, 1, 12),
);

/// Rasterizes [pools] and returns straight (non-premultiplied) RGBA bytes.
Future<Uint8List> rasterize(
  List<HeatPool> pools,
  Size size, {
  MapPalette palette = MapPalette.standard,
}) async {
  final recorder = ui.PictureRecorder();
  HeatmapBlobPainter(pools, palette: palette).paint(Canvas(recorder), size);
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.toInt(), size.height.toInt());
  final data = await image.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  );
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

class _MaxDb60Filter extends MapFilterNotifier {
  @override
  MapFilter build() => MapFilter(maxDb: 60);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  drift.driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('HeatBlobGeometry', () {
    final camera = cameraAt(17);
    final step = HeatCells.cellSizeDeg(17);

    test('two nearby cells merge into one region, far cells stay apart', () {
      final pools = HeatBlobGeometry.project([
        cell(center.latitude, center.longitude, 50),
        cell(center.latitude, center.longitude + step, 70),
        cell(center.latitude + 30 * step, center.longitude, 50),
      ], camera);
      expect(pools, hasLength(3));
      expect(pools[0].overlapWith(pools[1]), greaterThan(0));
      expect(pools[0].overlapWith(pools[2]), lessThan(0));

      final regions = HeatBlobGeometry.mergeRegions(pools);
      expect(regions, hasLength(2));
      expect(regions[0], [pools[0], pools[1]]);
      expect(regions[1], [pools[2]]);
    });

    test('chains of overlapping pools form one region', () {
      final pools = HeatBlobGeometry.project([
        for (var i = 0; i < 20; i++)
          cell(center.latitude, center.longitude + i * step, 50),
      ], camera);
      expect(pools, hasLength(20));
      expect(pools.first.overlaps(pools.last), isFalse);
      expect(HeatBlobGeometry.mergeRegions(pools), hasLength(1));
      expect(HeatBlobGeometry.mergeRegions(const []), isEmpty);
    });

    test('culls cells outside the viewport padded by the pool radius', () {
      final visible = HeatBlobGeometry.project([
        cell(center.latitude, center.longitude, 50),
      ], camera).single;
      final r = visible.radius;
      final pxPerStep =
          HeatBlobGeometry.project([
            cell(center.latitude, center.longitude + step, 50),
          ], camera).single.center.dx -
          visible.center.dx;
      // Just past the right edge but within one radius: kept.
      final inPad = (viewSize.width / 2 + r / 2) / pxPerStep;
      // Further than one radius past the right edge: culled.
      final outPad = (viewSize.width / 2 + r * 2) / pxPerStep;
      final pools = HeatBlobGeometry.project([
        cell(center.latitude, center.longitude + inPad * step, 50),
        cell(center.latitude, center.longitude + outPad * step, 50),
        cell(10, 20, 50),
      ], camera);
      expect(pools, hasLength(1));
      expect(pools.single.center.dx, greaterThan(viewSize.width));
    });

    test('influence radius scales with zoom and stays clamped', () {
      double radiusAt(double zoom) => HeatBlobGeometry.project([
        cell(center.latitude, center.longitude, 50),
      ], cameraAt(zoom)).single.radius;
      expect(radiusAt(18), greaterThan(radiusAt(16)));
      expect(radiusAt(19), greaterThan(radiusAt(18)));
      // Zoomed out, the cell floor wins: cells are 8 px wide (256 / 32).
      expect(radiusAt(3), closeTo(8 * HeatBlobGeometry.cellRadiusFactor, 1e-6));
      expect(radiusAt(22), HeatBlobGeometry.maxRadius);
      for (final z in [3.0, 10.0, 15.5, 22.0]) {
        expect(
          radiusAt(z),
          inInclusiveRange(
            HeatBlobGeometry.minRadius,
            HeatBlobGeometry.maxRadius,
          ),
        );
      }
    });

    test('pool colors follow DbColorScale bands', () {
      final levels = [30.0, 50.0, 70.0, 90.0];
      final pools = HeatBlobGeometry.project([
        for (var i = 0; i < levels.length; i++)
          cell(center.latitude, center.longitude + i * 5 * step, levels[i]),
      ], camera);
      expect(pools.map((p) => p.colorIn(MapPalette.standard)), [
        for (final db in levels) DbColorScale.colorFor(db),
      ]);
      expect(pools.map((p) => p.colorIn(MapPalette.thermal)), [
        for (final db in levels) MapPalette.thermal.colorFor(db),
      ]);
      expect(pools.map((p) => p.band), [
        DbBand.green,
        DbBand.yellow,
        DbBand.orange,
        DbBand.red,
      ]);
    });
  });

  group('HeatmapBlobPainter', () {
    test('alpha constants stay inside the design ranges', () {
      expect(HeatmapBlobPainter.peakAlpha, lessThanOrEqualTo(0.5));
      expect(HeatmapBlobPainter.coreAlpha, inInclusiveRange(0.38, 0.5));
      expect(HeatmapBlobPainter.washAlpha, inInclusiveRange(0.18, 0.32));
      expect(
        HeatmapBlobPainter.coreAlpha,
        lessThanOrEqualTo(HeatmapBlobPainter.peakAlpha),
      );
    });

    test('a lone pool core has the band color at core alpha', () async {
      const size = Size(64, 64);
      for (final band in DbBand.values) {
        final bytes = await rasterize([
          HeatPool(center: const Offset(32, 32), radius: 24, band: band),
        ], size);
        const i = (32 * 64 + 32) * 4;
        final color = DbColorScale.colorForBand(band);
        expect(bytes[i] / 255, closeTo(color.r, 0.03), reason: '$band red');
        expect(bytes[i + 1] / 255, closeTo(color.g, 0.03), reason: '$band g');
        expect(bytes[i + 2] / 255, closeTo(color.b, 0.03), reason: '$band b');
        expect(bytes[i + 3] / 255, closeTo(HeatmapBlobPainter.coreAlpha, 0.03));
        // Corner far outside the pool stays transparent.
        expect(bytes[3], 0);
      }
    });

    test('a lone pool core has the palette color for its band', () async {
      const size = Size(64, 64);
      for (final palette in [MapPalette.thermal, MapPalette.monoCrimson]) {
        for (final band in DbBand.values) {
          final bytes = await rasterize(
            [HeatPool(center: const Offset(32, 32), radius: 24, band: band)],
            size,
            palette: palette,
          );
          const i = (32 * 64 + 32) * 4;
          final color = palette.colorForBand(band);
          expect(bytes[i] / 255, closeTo(color.r, 0.03), reason: '$band r');
          expect(bytes[i + 1] / 255, closeTo(color.g, 0.03), reason: '$band g');
          expect(bytes[i + 2] / 255, closeTo(color.b, 0.03), reason: '$band b');
        }
      }
    });

    test('repaints when the palette changes', () {
      final pools = [
        HeatPool(center: Offset.zero, radius: 10, band: DbBand.green),
      ];
      final a = HeatmapBlobPainter(pools);
      expect(a.shouldRepaint(HeatmapBlobPainter(pools)), isFalse);
      expect(
        a.shouldRepaint(HeatmapBlobPainter(pools, palette: MapPalette.thermal)),
        isTrue,
      );
    });

    test('peak alpha never exceeds 0.5 however many pools stack', () async {
      const size = Size(64, 64);
      final pools = [
        for (var i = 0; i < 40; i++)
          HeatPool(
            center: Offset(28 + (i % 5) * 2, 28 + (i % 4) * 2),
            radius: 30,
            band: DbBand.values[i % DbBand.values.length],
          ),
      ];
      final bytes = await rasterize(pools, size);
      var maxAlpha = 0;
      for (var i = 3; i < bytes.length; i += 4) {
        if (bytes[i] > maxAlpha) maxAlpha = bytes[i];
      }
      expect(maxAlpha, greaterThan(0));
      expect(maxAlpha, lessThanOrEqualTo((0.5 * 255).ceil()));
    });

    test('draws nothing without pools', () {
      final painter = HeatmapBlobPainter(const []);
      final recorder = ui.PictureRecorder();
      painter.paint(Canvas(recorder), viewSize);
      recorder.endRecording().dispose();
      expect(painter.drawnCount, 0);
    });

    test('projects and paints 2000 cells within 16 ms', () {
      final camera = cameraAt(17);
      final step = HeatCells.cellSizeDeg(17);
      // A 40 x 50 grid of cells centered on the camera, all on screen.
      final cells = [
        for (var y = 0; y < 50; y++)
          for (var x = 0; x < 40; x++)
            cell(
              center.latitude + (y - 25) * step,
              center.longitude + (x - 20) * step,
              30 + (x + y) % 60,
            ),
      ];

      int frame() {
        final pools = HeatBlobGeometry.project(cells, camera);
        final painter = HeatmapBlobPainter(pools);
        final recorder = ui.PictureRecorder();
        painter.paint(Canvas(recorder), viewSize);
        recorder.endRecording().dispose();
        return painter.drawnCount;
      }

      // Warm up the JIT and the cached shaders before timing.
      for (var i = 0; i < 20; i++) {
        expect(frame(), 2000);
      }
      final samples = <int>[];
      final watch = Stopwatch();
      for (var i = 0; i < 31; i++) {
        watch
          ..reset()
          ..start();
        frame();
        watch.stop();
        samples.add(watch.elapsedMicroseconds);
      }
      samples.sort();
      final median = samples[samples.length ~/ 2];
      expect(
        median,
        lessThan(16000),
        reason: 'median frame ${median}us, samples $samples',
      );
    });
  });

  group('HeatmapBlobLayer', () {
    Widget map({
      required List<Override> overrides,
      List<Widget> below = const [],
    }) => ProviderScope(
      overrides: overrides,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: FlutterMap(
          options: const MapOptions(initialCenter: center, initialZoom: 17),
          children: [...below, const HeatmapBlobLayer()],
        ),
      ),
    );

    HeatmapBlobPainter painterOf(WidgetTester tester) =>
        tester
                .widget<CustomPaint>(find.byKey(HeatmapBlobLayer.paintKey))
                .painter!
            as HeatmapBlobPainter;

    testWidgets('paints with the palette from mapPaletteProvider', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer(
        overrides: [
          readingsInBoundsProvider.overrideWith(
            (ref, bounds) async => [
              reading(center.latitude, center.longitude, 70),
            ],
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const Directionality(
            textDirection: TextDirection.ltr,
            child: FlutterMap(
              options: MapOptions(initialCenter: center, initialZoom: 17),
              children: [HeatmapBlobLayer()],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.runAsync(
        () => container.read(mapPaletteSettingsProvider.future),
      );
      await tester.pump();
      expect(painterOf(tester).palette, MapPalette.standard);
      expect(painterOf(tester).pools, hasLength(1));

      await tester.runAsync(
        () => container
            .read(mapPaletteSettingsProvider.notifier)
            .setCustomColor(DbBand.orange, const Color(0xFF00AAFF)),
      );
      await tester.pump();
      final palette = painterOf(tester).palette;
      expect(palette, container.read(mapPaletteProvider));
      expect(palette.orange, const Color(0xFF00AAFF));
    });

    testWidgets('ignores pointer events', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        map(
          overrides: [
            readingsInBoundsProvider.overrideWith(
              (ref, bounds) async => [
                reading(center.latitude, center.longitude, 70),
              ],
            ),
          ],
          below: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: const SizedBox.expand(),
            ),
          ],
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(painterOf(tester).pools, hasLength(1));
      expect(
        find.ancestor(
          of: find.byKey(HeatmapBlobLayer.paintKey),
          matching: find.byWidgetPredicate(
            (w) => w is IgnorePointer && w.ignoring,
          ),
        ),
        findsWidgets,
      );
      await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
      await tester.pump(kDoubleTapTimeout);
      expect(taps, 1);
    });

    testWidgets('reads stored readings through the map filter', (tester) async {
      final database = AppDatabase.memory();
      addTearDown(database.close);
      final step = HeatCells.cellSizeDeg(17);
      await tester.runAsync(() async {
        final repo = ReadingRepository(database);
        await repo.insert(reading(center.latitude, center.longitude, 50));
        await repo.insert(
          reading(center.latitude, center.longitude + 3 * step, 55),
        );
        await repo.insert(
          reading(center.latitude + 3 * step, center.longitude, 85),
        );
      });
      await tester.pumpWidget(
        map(
          overrides: [
            databaseProvider.overrideWithValue(database),
            mapFilterProvider.overrideWith(_MaxDb60Filter.new),
          ],
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      await tester.pump();
      final pools = painterOf(tester).pools;
      expect(pools, hasLength(2));
      expect(pools.map((p) => p.band), everyElement(DbBand.yellow));

      // Let drift's zero-duration cancel timer fire before the test ends.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 10));
    });
  });
}
