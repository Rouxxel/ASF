import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../sensing/domain/paired_reading.dart';
import '../data/readings_query.dart';
import '../domain/db_color_scale.dart';
import '../domain/heat_cells.dart';

/// One circle in screen space.
class HeatCircle {
  const HeatCircle(this.center, this.radius, this.color);

  final Offset center;
  final double radius;
  final Color color;
}

/// Draws all heat cells with a single [CustomPainter].
class HeatmapPainter extends CustomPainter {
  HeatmapPainter(this.circles);

  /// Smallest circle radius in logical pixels.
  static const double minRadius = 4;

  /// Fill opacity of the circles.
  static const double opacity = 0.55;

  /// Projects [cells] through [camera]; the circle radius is half the cell
  /// width on screen.
  static List<HeatCircle> project(List<HeatCell> cells, MapCamera camera) {
    if (cells.isEmpty) return const [];
    final size = HeatCells.cellSizeDeg(camera.zoom);
    return [
      for (final c in cells)
        () {
          final center = camera.latLngToScreenOffset(
            LatLng(c.centerLat, c.centerLng),
          );
          final edge = camera.latLngToScreenOffset(
            LatLng(c.centerLat, c.centerLng + size / 2),
          );
          final radius = (edge - center).distance;
          return HeatCircle(
            center,
            radius < minRadius ? minRadius : radius,
            DbColorScale.colorFor(c.avgDb),
          );
        }(),
    ];
  }

  /// Circles to draw, in screen space.
  final List<HeatCircle> circles;

  /// Number of circles drawn by the latest [paint] call (off-screen circles
  /// are skipped).
  int drawnCount = 0;

  @override
  void paint(Canvas canvas, Size size) {
    final screen = Offset.zero & size;
    final paint = Paint()..style = PaintingStyle.fill;
    var drawn = 0;
    for (final c in circles) {
      if (!screen.inflate(c.radius).contains(c.center)) continue;
      paint.color = c.color.withValues(alpha: opacity);
      canvas.drawCircle(c.center, c.radius, paint);
      drawn++;
    }
    drawnCount = drawn;
  }

  @override
  bool shouldRepaint(HeatmapPainter oldDelegate) =>
      oldDelegate.circles != circles;
}

/// flutter_map layer showing recorded readings as an aggregated heatmap.
///
/// Readings come from [readingsInBoundsProvider]; cells are re-aggregated and
/// re-projected whenever the camera moves or the database changes.
class HeatmapLayer extends ConsumerStatefulWidget {
  const HeatmapLayer({super.key});

  @override
  ConsumerState<HeatmapLayer> createState() => _HeatmapLayerState();
}

class _HeatmapLayerState extends ConsumerState<HeatmapLayer> {
  List<PairedReading> _last = const [];

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final bounds = ReadingBounds.forViewport(camera.visibleBounds, camera.zoom);
    // Keep showing the previous readings while a new query loads.
    _last = ref.watch(readingsInBoundsProvider(bounds)).value ?? _last;
    final cells = HeatCells.aggregate(_last, camera.zoom);
    return IgnorePointer(
      child: CustomPaint(
        key: const ValueKey('heatmap-layer'),
        size: Size.infinite,
        painter: HeatmapPainter(HeatmapPainter.project(cells, camera)),
      ),
    );
  }
}
