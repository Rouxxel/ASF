import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Hardware faceplate shell (AESTHETIC.md 7.D.1): brushed gunmetal and
/// chrome with hex screws in the corners and a glossy acrylic lens
/// reflection across the top.
///
/// Used by the Walk deck and the Quick pin panels. Set [screws] to false
/// for small plates where the corner screws would crowd the content.
class AeroFaceplate extends StatelessWidget {
  const AeroFaceplate({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.screws = true,
  });

  final Widget child;

  /// Inner padding; keep at least 14 so the corner screws stay clear.
  final EdgeInsetsGeometry padding;

  /// Paints the four corner hex screws.
  final bool screws;

  static const BorderRadius _radius = BorderRadius.all(Radius.circular(14));

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AsfGradients.liquidChrome,
        borderRadius: _radius,
        border: Border.all(color: AsfColors.chromeLight),
        boxShadow: AsfShadows.depth,
      ),
      child: ClipRRect(
        borderRadius: _radius,
        child: CustomPaint(
          painter: _FaceplatePainter(screws: screws),
          foregroundPainter: const _LensPainter(),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Brushed streaks, the top specular rim and the four corner hex screws.
class _FaceplatePainter extends CustomPainter {
  const _FaceplatePainter({required this.screws});

  final bool screws;

  static const double _streakSpacing = 3;
  static const double _screwInset = 8;
  static const double _screwRadius = 3.5;

  @override
  void paint(Canvas canvas, Size size) {
    final streak = Paint()
      ..color = AsfColors.brushedStreak
      ..strokeWidth = 1;
    for (var y = 1.0; y < size.height; y += _streakSpacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), streak);
    }
    canvas.drawLine(
      Offset.zero,
      Offset(size.width, 0),
      Paint()
        ..color = AsfColors.specularRim
        ..strokeWidth = 1,
    );
    if (!screws) return;
    if (size.width < 4 * _screwInset || size.height < 4 * _screwInset) return;
    for (final center in [
      const Offset(_screwInset, _screwInset),
      Offset(size.width - _screwInset, _screwInset),
      Offset(_screwInset, size.height - _screwInset),
      Offset(size.width - _screwInset, size.height - _screwInset),
    ]) {
      _paintScrew(canvas, center);
    }
  }

  void _paintScrew(Canvas canvas, Offset c) {
    final rect = Rect.fromCircle(center: c, radius: _screwRadius);
    canvas
      ..drawCircle(
        c,
        _screwRadius,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.4, -0.4),
            colors: [AsfColors.chromeLight, AsfColors.chromeDark],
          ).createShader(rect),
      )
      ..drawCircle(
        c,
        _screwRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = AsfColors.obsidianVoid,
      );
    final hex = Path();
    const socket = _screwRadius * 0.55;
    for (var i = 0; i < 6; i++) {
      final a = math.pi / 6 + i * math.pi / 3;
      final p = c + Offset(math.cos(a), math.sin(a)) * socket;
      i == 0 ? hex.moveTo(p.dx, p.dy) : hex.lineTo(p.dx, p.dy);
    }
    hex.close();
    canvas.drawPath(hex, Paint()..color = AsfColors.obsidianVoid);
  }

  @override
  bool shouldRepaint(_FaceplatePainter oldDelegate) =>
      oldDelegate.screws != screws;
}

/// Glossy acrylic lens reflection: a faint curved sheet over the upper part
/// of the faceplate. Kept below 12% white so text under it stays legible.
class _LensPainter extends CustomPainter {
  const _LensPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final h = math.min(size.height * 0.4, 120.0);
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, h * 0.45)
      ..quadraticBezierTo(size.width * 0.5, h * 0.7, 0, h)
      ..close();
    final rect = Rect.fromLTWH(0, 0, size.width, h);
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AsfColors.specularWhite.withValues(alpha: 0.1),
            AsfColors.glossBottom,
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_LensPainter oldDelegate) => false;
}
