import 'package:material_ui/material_ui.dart';

import '../asf_theme.dart';
import '../tokens.dart';

/// Recessed LCD/VFD telemetry well (AESTHETIC.md section 3.D).
///
/// A liquid-chrome bezel around an obsidian well with a darker top edge, a
/// dot-matrix grid and a curved glare across the upper diagonal. The [value]
/// glows in [glowColor] (use [AsfColors.phosphorEmerald], [AsfColors.amberPeak]
/// or [AsfColors.crimsonPulse]); the optional [label] sits above it and the
/// optional [unit] follows it on the same baseline. All text is JetBrains Mono
/// with tabular figures and scales down instead of wrapping or overflowing.
class AeroLcdDisplay extends StatelessWidget {
  const AeroLcdDisplay({
    super.key,
    required this.value,
    this.label,
    this.unit,
    this.glowColor = AsfColors.phosphorEmerald,
    this.valueFontSize = 28,
  });

  /// Main readout, e.g. `62.4` or `00:12:31`.
  final String value;

  /// Caption above the value, e.g. `LEQ` or `SAVED`.
  final String? label;

  /// Unit after the value, e.g. `dB`.
  final String? unit;

  /// Color of the value and of its soft outer glow.
  final Color glowColor;

  /// Font size of [value]; label and unit are derived from it.
  final double valueFontSize;

  static const _tabular = [FontFeature.tabularFigures()];
  static const _outerRadius = BorderRadius.all(Radius.circular(12));
  static const _wellRadius = BorderRadius.all(Radius.circular(9));

  @override
  Widget build(BuildContext context) {
    final semantics = [label, value, unit].whereType<String>().join(' ');
    final labelStyle = TextStyle(
      fontFamily: asfMonoFamily,
      fontSize: (valueFontSize * 0.4).clamp(10, 14).toDouble(),
      letterSpacing: 1.2,
      color: AsfColors.textMuted,
      fontFeatures: _tabular,
      shadows: AsfShadows.text,
    );
    final valueStyle = TextStyle(
      fontFamily: asfMonoFamily,
      fontSize: valueFontSize,
      fontWeight: FontWeight.w600,
      color: glowColor,
      fontFeatures: _tabular,
      shadows: AsfShadows.vfdGlow(glowColor),
    );
    final unitStyle = TextStyle(
      fontFamily: asfMonoFamily,
      fontSize: (valueFontSize * 0.45).clamp(10, 18).toDouble(),
      fontWeight: FontWeight.w500,
      color: glowColor.withValues(alpha: 0.8),
      fontFeatures: _tabular,
      shadows: AsfShadows.vfdGlow(glowColor),
    );

    return Semantics(
      container: true,
      label: semantics,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AsfGradients.liquidChrome,
          borderRadius: _outerRadius,
          border: Border.all(color: AsfColors.chromeLight),
          boxShadow: AsfShadows.depth,
        ),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: ClipRRect(
            borderRadius: _wellRadius,
            child: CustomPaint(
              painter: const _WellPainter(),
              foregroundPainter: const _GlarePainter(),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (label != null)
                        Text(
                          label!,
                          maxLines: 1,
                          softWrap: false,
                          style: labelStyle,
                        ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            value,
                            maxLines: 1,
                            softWrap: false,
                            style: valueStyle,
                          ),
                          if (unit != null) ...[
                            const SizedBox(width: 4),
                            Text(
                              unit!,
                              maxLines: 1,
                              softWrap: false,
                              style: unitStyle,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints the obsidian well, its top inner shadow and the dot-matrix grid.
class _WellPainter extends CustomPainter {
  const _WellPainter();

  static const double _pitch = 4;
  static const double _dot = 1;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()..shader = AsfGradients.vfdWell.createShader(rect),
    );

    // Inner shadow on the top edge: Flutter has no inset BoxShadow.
    final shadowHeight = (size.height * 0.35).clamp(0, 14).toDouble();
    final shadowRect = Rect.fromLTWH(0, 0, size.width, shadowHeight);
    canvas.drawRect(
      shadowRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AsfColors.black.withValues(alpha: 0.9),
            AsfColors.black.withValues(alpha: 0),
          ],
        ).createShader(shadowRect),
    );

    final dots = Paint()..color = AsfColors.dotMatrix;
    for (var y = _pitch / 2; y < size.height; y += _pitch) {
      for (var x = _pitch / 2; x < size.width; x += _pitch) {
        canvas.drawRect(Rect.fromLTWH(x, y, _dot, _dot), dots);
      }
    }
  }

  @override
  bool shouldRepaint(_WellPainter oldDelegate) => false;
}

/// Paints the curved glass glare across the upper diagonal, over the text.
class _GlarePainter extends CustomPainter {
  const _GlarePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height * 0.15)
      ..quadraticBezierTo(
        size.width * 0.45,
        size.height * 0.3,
        0,
        size.height * 0.65,
      )
      ..close();
    canvas.drawPath(
      path,
      Paint()..shader = AsfGradients.vfdGlare.createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GlarePainter oldDelegate) => false;
}
