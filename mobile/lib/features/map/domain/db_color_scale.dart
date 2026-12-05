import 'dart:ui' show Color;

import '../../../core/theme/tokens.dart';

/// Noise level bands from FR-1.2.
enum DbBand { green, yellow, orange, red }

/// Heatmap band colors. Green reuses the telemetry emerald token.
abstract final class DbBandColors {
  static const Color green = AsfColors.extra;
  static const Color yellow = Color(0xFFFFD60A);
  static const Color orange = Color(0xFFFF8A00);
  static const Color red = Color(0xFFFF1E38);
}

/// Maps decibel values to heatmap bands and colors.
abstract final class DbColorScale {
  /// Lower bound (inclusive) of the yellow band.
  static const double yellowFrom = 45;

  /// Lower bound (inclusive) of the orange band.
  static const double orangeFrom = 65;

  /// Lower bound (inclusive) of the red band.
  static const double redFrom = 80;

  /// Returns the band for [db]. Below 45 is green, 45 to under 65 yellow,
  /// 65 to under 80 orange, and 80 or above red.
  static DbBand bandFor(double db) {
    if (db >= redFrom) return DbBand.red;
    if (db >= orangeFrom) return DbBand.orange;
    if (db >= yellowFrom) return DbBand.yellow;
    return DbBand.green;
  }

  /// Returns the display color for [band].
  static Color colorForBand(DbBand band) => switch (band) {
    DbBand.green => DbBandColors.green,
    DbBand.yellow => DbBandColors.yellow,
    DbBand.orange => DbBandColors.orange,
    DbBand.red => DbBandColors.red,
  };

  /// Returns the display color for [db].
  static Color colorFor(double db) => colorForBand(bandFor(db));
}
