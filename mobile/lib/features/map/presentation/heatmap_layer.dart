import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/theme/tokens.dart';
import '../../sensing/domain/paired_reading.dart';
import '../../settings/data/settings_repository.dart';
import '../data/readings_query.dart';
import '../domain/heat_cells.dart';
import '../domain/map_palette.dart';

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

  /// Width of the dark halo ring around each circle, in logical pixels.
  static const double haloWidth = 1.5;

  /// Opacity of the dark halo ring.
  static const double haloOpacity = 0.45;

  /// Projects [cells] through [camera]; the circle radius is half the cell
  /// width on screen. Circles take their band color from [palette].
  static List<HeatCircle> project(
    List<HeatCell> cells,
    MapCamera camera, {
    MapPalette palette = MapPalette.standard,
  }) {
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
            palette.colorFor(c.avgDb),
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
    final visible = [
      for (final c in circles)
        if (screen.inflate(c.radius + haloWidth).contains(c.center)) c,
    ];
    // All halos first, so a neighbouring dot's fill is never darkened by
    // another dot's halo; the ring only shows around the outside.
    final halo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = haloWidth
      ..color = AsfColors.obsidianVoid.withValues(alpha: haloOpacity);
    for (final c in visible) {
      canvas.drawCircle(c.center, c.radius + haloWidth / 2, halo);
    }
    final paint = Paint()..style = PaintingStyle.fill;
    for (final c in visible) {
      paint.color = c.color.withValues(alpha: opacity);
      canvas.drawCircle(c.center, c.radius, paint);
    }
    drawnCount = visible.length;
  }

  @override
  bool shouldRepaint(HeatmapPainter oldDelegate) =>
      oldDelegate.circles != circles;
}

/// flutter_map layer showing recorded readings as an aggregated heatmap.
///
/// Readings come from [readingsInBoundsProvider]; cells are re-aggregated and
/// re-projected whenever the camera moves, the database changes or the
/// [mapPaletteProvider] palette changes.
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
    final palette = ref.watch(mapPaletteProvider);
    final cells = HeatCells.aggregate(_last, camera.zoom);
    return IgnorePointer(
      child: CustomPaint(
        key: const ValueKey('heatmap-layer'),
        size: Size.infinite,
        painter: HeatmapPainter(
          HeatmapPainter.project(cells, camera, palette: palette),
        ),
      ),
    );
  }
}
