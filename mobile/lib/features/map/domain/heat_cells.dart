import 'dart:math' as math;

import '../../sensing/domain/paired_reading.dart';

/// One aggregated heatmap cell.
class HeatCell {
  const HeatCell({
    required this.centerLat,
    required this.centerLng,
    required this.avgDb,
    required this.count,
  });

  final double centerLat;
  final double centerLng;

  /// Energy-average level of the readings in this cell, in dB.
  final double avgDb;

  /// Number of readings aggregated into this cell.
  final int count;

  @override
  String toString() =>
      'HeatCell(centerLat: $centerLat, centerLng: $centerLng, '
      'avgDb: $avgDb, count: $count)';
}

/// Snaps readings to a zoom-dependent grid and aggregates them.
abstract final class HeatCells {
  /// Each web-mercator tile is split into this many cells per side.
  static const int cellsPerTile = 32;

  /// Zoom values are clamped to this range.
  static const double minZoom = 0;
  static const double maxZoom = 22;

  /// Cell edge length in degrees for [zoom].
  ///
  /// Formula: `cellSizeDeg = 360 / (2^zoom * 32)`.
  ///
  /// A web-mercator tile at [zoom] spans `360 / 2^zoom` degrees of longitude;
  /// each tile is divided into 32 x 32 cells. The same degree size is used for
  /// latitude and longitude. Each zoom step halves the size exactly (a power
  /// of two), so grids nest and a higher zoom never yields fewer cells.
  static double cellSizeDeg(double zoom) {
    final z = zoom.clamp(minZoom, maxZoom).toDouble();
    return 360.0 / (math.pow(2, z) * cellsPerTile);
  }

  /// Aggregates [readings] into grid cells for [zoom].
  ///
  /// The cell value is the energy average of `dbAvg`:
  /// `10 * log10(mean(10^(db / 10)))`. Output order is by first appearance.
  static List<HeatCell> aggregate(
    Iterable<PairedReading> readings,
    double zoom,
  ) {
    final size = cellSizeDeg(zoom);
    final cells = <int, _Acc>{};
    for (final r in readings) {
      final ix = ((r.lon + 180) / size).floor();
      final iy = ((r.lat + 90) / size).floor();
      final acc = cells.putIfAbsent((iy << 32) | ix, () => _Acc(ix, iy));
      acc.energy += math.pow(10, r.dbAvg / 10);
      acc.count++;
    }
    return [
      for (final a in cells.values)
        HeatCell(
          centerLat: (a.iy + 0.5) * size - 90,
          centerLng: (a.ix + 0.5) * size - 180,
          avgDb: 10 * math.log(a.energy / a.count) / math.ln10,
          count: a.count,
        ),
    ];
  }
}

class _Acc {
  _Acc(this.ix, this.iy);

  final int ix;
  final int iy;
  double energy = 0;
  int count = 0;
}
