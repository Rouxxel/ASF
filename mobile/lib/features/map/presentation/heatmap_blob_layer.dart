import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../../core/theme/tokens.dart';
import '../../sensing/domain/paired_reading.dart';
import '../../settings/data/settings_repository.dart';
import '../data/readings_query.dart';
import '../domain/db_color_scale.dart';
import '../domain/heat_cells.dart';
import '../domain/map_palette.dart';

/// One soft heat pool in screen space (logical pixels).
@immutable
class HeatPool {
  const HeatPool({
    required this.center,
    required this.radius,
    required this.band,
  });

  final Offset center;

  /// Influence radius: the gradient fades to transparent at this distance.
  final double radius;

  /// dB band of the aggregated cell; picks the pool color.
  final DbBand band;

  /// Pool color in [palette], identical to the dot layer's color for the
  /// same level.
  Color colorIn(MapPalette palette) => palette.colorForBand(band);

  /// How deep this pool and [other] overlap, in logical pixels
  /// (`radius + other.radius - distance`). Positive means they merge.
  double overlapWith(HeatPool other) =>
      radius + other.radius - (center - other.center).distance;

  /// Whether this pool and [other] blend into one region.
  bool overlaps(HeatPool other) => overlapWith(other) > 0;

  @override
  String toString() => 'HeatPool(center: $center, radius: $radius, $band)';
}

/// Pure geometry of the blob heatmap: projection, influence radius, culling
/// and the merge model. Nothing here paints.
abstract final class HeatBlobGeometry {
  /// Influence radius as a multiple of the on-screen cell width. Above 0.5,
  /// so neighbouring cells always overlap and merge.
  static const double cellRadiusFactor = 1.25;

  /// Ground influence radius of one cell in metres. Projected through the
  /// camera, so pools grow when zooming in.
  static const double influenceMetres = 15;

  /// Radius bounds in logical pixels.
  static const double minRadius = 6;
  static const double maxRadius = 96;

  static const double _metresPerDegree = 111320;

  /// Projects [cells] through [camera] into pools.
  ///
  /// The radius is the larger of [cellRadiusFactor] cell widths and
  /// [influenceMetres] on the ground, clamped to [minRadius]..[maxRadius].
  /// Cells whose pool cannot touch the viewport (padded by the pool radius)
  /// are culled.
  static List<HeatPool> project(List<HeatCell> cells, MapCamera camera) {
    if (cells.isEmpty) return const [];
    // Web mercator is conformal: the horizontal scale at the camera center
    // holds for every latitude once corrected by 1 / cos(lat).
    final origin = camera.latLngToScreenOffset(camera.center);
    final oneDegree = camera.latLngToScreenOffset(
      LatLng(camera.center.latitude, camera.center.longitude + 1),
    );
    final pxPerDegreeLng = (oneDegree - origin).distance;
    final cellRadius =
        HeatCells.cellSizeDeg(camera.zoom) * pxPerDegreeLng * cellRadiusFactor;
    final viewport = Offset.zero & camera.nonRotatedSize;
    final pools = <HeatPool>[];
    for (final c in cells) {
      final cosLat = math.cos(c.centerLat * math.pi / 180).abs();
      final metresRadius = cosLat < 1e-6
          ? maxRadius
          : influenceMetres / (_metresPerDegree * cosLat) * pxPerDegreeLng;
      final radius = math
          .max(cellRadius, metresRadius)
          .clamp(minRadius, maxRadius)
          .toDouble();
      final center = camera.latLngToScreenOffset(
        LatLng(c.centerLat, c.centerLng),
      );
      if (!viewport.inflate(radius).contains(center)) continue;
      pools.add(
        HeatPool(
          center: center,
          radius: radius,
          band: DbColorScale.bandFor(c.avgDb),
        ),
      );
    }
    return pools;
  }

  /// Groups [pools] into merged regions: two pools share a region when they
  /// overlap directly or through a chain of overlapping pools. Regions keep
  /// the input order of their first pool; pools keep input order inside.
  static List<List<HeatPool>> mergeRegions(List<HeatPool> pools) {
    if (pools.isEmpty) return const [];
    final parent = List<int>.generate(pools.length, (i) => i);
    int find(int i) {
      while (parent[i] != i) {
        parent[i] = parent[parent[i]];
        i = parent[i];
      }
      return i;
    }

    // Spatial hash: overlapping pools are at most 2 * maxR apart, so only
    // the 3 x 3 neighbouring buckets need checking.
    var maxR = 0.0;
    for (final p in pools) {
      if (p.radius > maxR) maxR = p.radius;
    }
    final bucket = math.max(2 * maxR, 1.0);
    final grid = <(int, int), List<int>>{};
    for (var i = 0; i < pools.length; i++) {
      final c = pools[i].center;
      final key = ((c.dx / bucket).floor(), (c.dy / bucket).floor());
      for (var dx = -1; dx <= 1; dx++) {
        for (var dy = -1; dy <= 1; dy++) {
          final others = grid[(key.$1 + dx, key.$2 + dy)];
          if (others == null) continue;
          for (final j in others) {
            if (pools[i].overlaps(pools[j])) {
              final a = find(i);
              final b = find(j);
              if (a != b) parent[math.max(a, b)] = math.min(a, b);
            }
          }
        }
      }
      (grid[key] ??= []).add(i);
    }

    final byRoot = <int, List<HeatPool>>{};
    for (var i = 0; i < pools.length; i++) {
      (byRoot[find(i)] ??= []).add(pools[i]);
    }
    return byRoot.values.toList();
  }
}

/// Paints all pools in one pass: radial gradients composited with
/// [BlendMode.screen] inside a single `saveLayer`, plus a faint specular rim.
/// Pool colors come from [palette].
class HeatmapBlobPainter extends CustomPainter {
  HeatmapBlobPainter(this.pools, {this.palette = MapPalette.standard});

  /// Opacity of the composited layer. Screen blending never exceeds full
  /// alpha inside the layer, so no pixel of the heatmap exceeds this alpha,
  /// however many pools overlap.
  static const double peakAlpha = 0.5;

  /// Final alpha at the center of a lone pool.
  static const double coreAlpha = 0.44;

  /// Final alpha of the outer wash of a lone pool.
  static const double washAlpha = 0.25;

  /// Final alpha of the 1 px specular rim.
  static const double rimAlpha = 0.08;

  /// Gradient stops (fraction of the radius) for core, inner core, wash and
  /// the transparent edge.
  static const List<double> stops = [0, 0.3, 0.6, 1];

  /// Pools to draw, already culled by [HeatBlobGeometry.project].
  final List<HeatPool> pools;

  /// Band colors of the pools.
  final MapPalette palette;

  /// Number of pools drawn by the latest [paint] call.
  int drawnCount = 0;

  // Only the alpha of a saveLayer paint is used (as layer opacity).
  static final Paint _layerPaint = Paint()
    ..color = AsfColors.specularWhite.withValues(alpha: peakAlpha);

  static final Paint _rimPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..blendMode = BlendMode.screen
    ..color = AsfColors.specularWhite.withValues(alpha: rimAlpha / peakAlpha);

  static final Path _rims = Path();

  // One unit-radius gradient per band and palette, built once. Each pool
  // reuses it via a canvas transform, so painting allocates no shaders or
  // paints. Only a few palettes are kept: editing a custom color creates a
  // new palette each step.
  static const int _maxCachedPalettes = 4;
  static final Map<MapPalette, Map<DbBand, Paint>> _fillPaints = {};

  static Map<DbBand, Paint> _fillsFor(MapPalette palette) {
    final cached = _fillPaints.remove(palette);
    // Re-inserting keeps the map ordered from least to most recently used.
    final fills =
        cached ??
        {for (final band in DbBand.values) band: _fillFor(palette, band)};
    _fillPaints[palette] = fills;
    while (_fillPaints.length > _maxCachedPalettes) {
      _fillPaints.remove(_fillPaints.keys.first);
    }
    return fills;
  }

  static Paint _fillFor(MapPalette palette, DbBand band) {
    final color = palette.colorForBand(band);
    Color at(double alpha) => color.withValues(alpha: alpha / peakAlpha);
    final gradient = RadialGradient(
      colors: [at(coreAlpha), at(coreAlpha * 0.9), at(washAlpha), at(0)],
      stops: stops,
    );
    return Paint()
      ..blendMode = BlendMode.screen
      ..shader = gradient.createShader(
        Rect.fromCircle(center: Offset.zero, radius: 1),
      );
  }

  @override
  void paint(Canvas canvas, Size size) {
    drawnCount = pools.length;
    if (pools.isEmpty) return;
    canvas.saveLayer(Offset.zero & size, _layerPaint);
    final fills = _fillsFor(palette);
    for (final p in pools) {
      canvas
        ..save()
        ..translate(p.center.dx, p.center.dy)
        ..scale(p.radius)
        ..drawCircle(Offset.zero, 1, fills[p.band]!)
        ..restore();
    }
    // All rims go into one reused path: one stroke call instead of one per
    // pool keeps recording cheap.
    final rims = _rims..reset();
    for (final p in pools) {
      rims.addOval(Rect.fromCircle(center: p.center, radius: p.radius - 0.5));
    }
    canvas.drawPath(rims, _rimPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(HeatmapBlobPainter oldDelegate) =>
      oldDelegate.pools != pools || oldDelegate.palette != palette;
}

/// flutter_map layer showing recorded readings as merged, translucent
/// liquid-glass pools.
///
/// Uses the same data path as the dot heatmap: [readingsInBoundsProvider]
/// (so map filters apply) aggregated with [HeatCells] for the camera zoom.
/// Colors follow [mapPaletteProvider].
class HeatmapBlobLayer extends ConsumerStatefulWidget {
  const HeatmapBlobLayer({super.key});

  /// Key of the [CustomPaint] carrying the [HeatmapBlobPainter].
  static const Key paintKey = ValueKey('heatmap-blob-layer');

  @override
  ConsumerState<HeatmapBlobLayer> createState() => _HeatmapBlobLayerState();
}

class _HeatmapBlobLayerState extends ConsumerState<HeatmapBlobLayer> {
  List<PairedReading> _last = const [];

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final bounds = ReadingBounds.forViewport(camera.visibleBounds, camera.zoom);
    // Keep showing the previous readings while a new query loads.
    _last = ref.watch(readingsInBoundsProvider(bounds)).value ?? _last;
    final palette = ref.watch(mapPaletteProvider);
    final cells = HeatCells.aggregate(_last, camera.zoom);
    return IgnorePointer(
      child: CustomPaint(
        key: HeatmapBlobLayer.paintKey,
        size: Size.infinite,
        painter: HeatmapBlobPainter(
          HeatBlobGeometry.project(cells, camera),
          palette: palette,
        ),
      ),
    );
  }
}
