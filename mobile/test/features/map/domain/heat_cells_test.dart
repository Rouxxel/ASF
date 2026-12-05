import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/map/domain/heat_cells.dart';
import 'package:mobile/features/sensing/domain/paired_reading.dart';

PairedReading r(double lat, double lon, double db) => PairedReading(
  lat: lat,
  lon: lon,
  accuracyM: 5,
  dbAvg: db,
  dbMin: db,
  dbMax: db,
  recordedAt: DateTime(2026),
);

void main() {
  test('two readings in one cell give count 2 and energy average', () {
    final cells = HeatCells.aggregate([
      r(10.00001, 20.00001, 60),
      r(10.00002, 20.00002, 70),
    ], 15);
    expect(cells, hasLength(1));
    expect(cells.single.count, 2);
    // 10 * log10((1e6 + 1e7) / 2) = 67.40...
    expect(cells.single.avgDb, closeTo(67.4036, 0.001));
  });

  test('identical levels average to the same level', () {
    final cells = HeatCells.aggregate([r(1, 1, 50), r(1, 1, 50)], 10);
    expect(cells.single.avgDb, closeTo(50, 1e-9));
  });

  test('cell center lies within half a cell of its readings', () {
    final cell = HeatCells.aggregate([r(10.0001, 20.0001, 55)], 15).single;
    final half = HeatCells.cellSizeDeg(15) / 2;
    expect((cell.centerLat - 10.0001).abs(), lessThanOrEqualTo(half));
    expect((cell.centerLng - 20.0001).abs(), lessThanOrEqualTo(half));
  });

  test('far apart readings produce separate cells', () {
    final cells = HeatCells.aggregate([r(10, 20, 60), r(-33, 151, 70)], 12);
    expect(cells, hasLength(2));
  });

  test('empty input gives no cells', () {
    expect(HeatCells.aggregate(const [], 12), isEmpty);
  });

  test('cell size shrinks with zoom', () {
    expect(HeatCells.cellSizeDeg(10), HeatCells.cellSizeDeg(9) / 2);
  });

  test('higher zoom yields equal or more cells', () {
    final data = [
      for (var i = 0; i < 500; i++)
        r(48 + (i % 25) * 0.0007, 2 + (i ~/ 25) * 0.0009, 40.0 + i % 40),
    ];
    var previous = 0;
    for (var z = 0; z <= 22; z++) {
      final n = HeatCells.aggregate(data, z.toDouble()).length;
      expect(n, greaterThanOrEqualTo(previous), reason: 'zoom $z');
      previous = n;
    }
  });

  test('10000 readings aggregate in under 100 ms', () {
    final data = [
      for (var i = 0; i < 10000; i++)
        r(48 + (i % 100) * 0.0003, 2 + (i ~/ 100) * 0.0003, 35.0 + i % 50),
    ];
    HeatCells.aggregate(data, 16); // warm-up
    final sw = Stopwatch()..start();
    final cells = HeatCells.aggregate(data, 16);
    sw.stop();
    expect(cells, isNotEmpty);
    expect(sw.elapsedMilliseconds, lessThan(100));
  });
}
