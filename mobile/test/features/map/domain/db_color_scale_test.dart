import 'package:mobile/features/map/domain/db_color_scale.dart';
import 'package:mobile/features/sensing/domain/paired_reading.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DbColorScale.bandFor', () {
    test('maps boundary values to bands', () {
      expect(DbColorScale.bandFor(44.9), DbBand.green);
      expect(DbColorScale.bandFor(45), DbBand.yellow);
      expect(DbColorScale.bandFor(64.9), DbBand.yellow);
      expect(DbColorScale.bandFor(65), DbBand.orange);
      expect(DbColorScale.bandFor(79.9), DbBand.orange);
      expect(DbColorScale.bandFor(80), DbBand.red);
    });

    test('handles extremes', () {
      expect(DbColorScale.bandFor(0), DbBand.green);
      expect(DbColorScale.bandFor(130), DbBand.red);
    });

    test('colors differ per band and match band lookup', () {
      final colors = DbBand.values.map(DbColorScale.colorForBand).toSet();
      expect(colors.length, 4);
      expect(DbColorScale.colorFor(70), DbBandColors.orange);
    });
  });

  group('PairedReading', () {
    PairedReading make({double dbAvg = 50}) => PairedReading(
      lat: 1.5,
      lon: 2.5,
      accuracyM: 8,
      dbAvg: dbAvg,
      dbMin: 40,
      dbMax: 60,
      recordedAt: DateTime.utc(2025, 1, 1),
    );

    test('has value equality and hashCode', () {
      expect(make(), make());
      expect(make().hashCode, make().hashCode);
      expect(make(), isNot(make(dbAvg: 51)));
    });
  });
}
