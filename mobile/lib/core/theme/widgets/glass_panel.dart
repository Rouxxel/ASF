import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Smoked Aero glass container: blurred backdrop, tinted gradient fill,
/// specular top/left rim, accent bottom/right rim and a depth shadow.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;

  static const double _rim = 1;

  @override
  Widget build(BuildContext context) {
    final inner = BorderRadius.only(
      topLeft: _shrink(borderRadius.topLeft),
      topRight: _shrink(borderRadius.topRight),
      bottomLeft: _shrink(borderRadius.bottomLeft),
      bottomRight: _shrink(borderRadius.bottomRight),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: AsfShadows.depth,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AsfColors.glassBorderTop, AsfColors.glassBorderBottom],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(_rim),
        child: ClipRRect(
          borderRadius: inner,
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: AsfGlass.blurSigma,
              sigmaY: AsfGlass.blurSigma,
            ),
            child: DecoratedBox(
              decoration: const BoxDecoration(gradient: AsfGradients.glass),
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
  }

  static Radius _shrink(Radius r) =>
      Radius.elliptical((r.x - _rim).clamp(0, r.x), (r.y - _rim).clamp(0, r.y));
}
