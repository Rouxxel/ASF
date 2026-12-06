import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../motion.dart';
import '../tokens.dart';

/// Orientation-aware Obsidian Aero backdrop (AESTHETIC.md section 7.B).
///
/// Shows [portraitAsset] when its box is taller than wide and
/// [landscapeAsset] otherwise, cropped with `BoxFit.cover`. The image slowly
/// breathes (scale 1.0 to [AsfDurations.backgroundBreathScale]) and drifts
/// through the motion budget, under a radial [AsfGradients.vignette].
/// [child] is laid out on top, filling the same box.
///
/// Use it as a `Scaffold` body (or behind a sheet); the Map screen keeps the
/// map as its background.
class AeroBackground extends StatelessWidget {
  const AeroBackground({super.key, this.child});

  /// Content drawn over the backdrop and vignette.
  final Widget? child;

  /// Portrait backdrop image.
  static const String portraitAsset = 'assets/images/bckgrnd_vertical.webp';

  /// Landscape backdrop image.
  static const String landscapeAsset = 'assets/images/bckgrnd_horizontal.webp';

  /// Share of the breathing margin used for drift, so the scaled image
  /// always covers the box edges.
  static const double _driftShare = 0.8;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.hasBoundedWidth && constraints.hasBoundedHeight
            ? constraints.biggest
            : MediaQuery.sizeOf(context);
        final asset = size.width > size.height ? landscapeAsset : portraitAsset;
        return Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: AsfColors.obsidianVoid),
            ClipRect(
              child: AeroRepeatingAnimation(
                duration: AsfDurations.backgroundDrift,
                builder: (context, t, image) =>
                    Transform(transform: _drift(t, size), child: image),
                child: Image.asset(
                  asset,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                ),
              ),
            ),
            const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: AsfGradients.vignette),
              ),
            ),
            ?child,
          ],
        );
      },
    );
  }

  /// Breathing scale and drift offset for cycle position [t] (0..1).
  ///
  /// Both are 0 at t = 0 (the rest value), so motion off shows the image
  /// unscaled and centered.
  static Matrix4 _drift(double t, Size size) {
    final angle = 2 * math.pi * t;
    final breath = (1 - math.cos(angle)) / 2;
    final scale = 1 + (AsfDurations.backgroundBreathScale - 1) * breath;
    final marginX = size.width * (scale - 1) / 2 * _driftShare;
    final marginY = size.height * (scale - 1) / 2 * _driftShare;
    final dx = marginX * math.sin(angle);
    final dy = marginY * math.sin(2 * angle);
    final cx = size.width / 2;
    final cy = size.height / 2;
    return Matrix4.translationValues(cx + dx, cy + dy, 0)
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-cx, -cy, 0, 1);
  }
}
