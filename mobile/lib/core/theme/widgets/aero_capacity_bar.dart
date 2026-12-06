import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Storage capacity bar (AESTHETIC.md section 7.E): a liquid-glow fill from
/// emerald to crimson inside a recessed chrome track.
///
/// [value] is the used fraction; it is clamped to 0..1 (NaN counts as 0).
/// When the clamped value is above [warningThreshold] the bar shows a crimson
/// warning glow.
class AeroCapacityBar extends StatelessWidget {
  const AeroCapacityBar({
    super.key,
    required this.value,
    this.warningThreshold = 0.9,
    this.height = 14,
    this.semanticsLabel,
  }) : assert(warningThreshold >= 0 && warningThreshold <= 1),
       assert(height > 4);

  final double value;
  final double warningThreshold;
  final double height;
  final String? semanticsLabel;

  /// Key of the fill box; its width is the track width times [clampedValue].
  static const Key fillKey = ValueKey('AeroCapacityBar.fill');

  /// Key of the warning glow, present only while [isWarning].
  static const Key warningGlowKey = ValueKey('AeroCapacityBar.warningGlow');

  /// Bezel thickness around the recessed track.
  static const double bezel = 2;

  double get clampedValue => value.isNaN ? 0 : value.clamp(0.0, 1.0);

  bool get isWarning => clampedValue > warningThreshold;

  @override
  Widget build(BuildContext context) {
    final fraction = clampedValue;
    final outer = BorderRadius.circular(height / 2);
    final inner = BorderRadius.circular((height - 2 * bezel) / 2);

    Widget bar = DecoratedBox(
      decoration: BoxDecoration(
        gradient: AsfGradients.liquidChrome,
        borderRadius: outer,
      ),
      child: Padding(
        padding: const EdgeInsets.all(bezel),
        child: ClipRRect(
          borderRadius: inner,
          child: DecoratedBox(
            decoration: const BoxDecoration(gradient: AsfGradients.vfdWell),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(
                key: fillKey,
                widthFactor: fraction,
                heightFactor: 1,
                child: CustomPaint(
                  painter: _CapacityFillPainter(fraction: fraction),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (isWarning) {
      bar = DecoratedBox(
        key: warningGlowKey,
        decoration: BoxDecoration(
          borderRadius: outer,
          boxShadow: AsfShadows.glowAccent,
        ),
        child: bar,
      );
    }

    return Semantics(
      label: semanticsLabel,
      value: '${(fraction * 100).round()}%',
      child: SizedBox(height: height, width: double.infinity, child: bar),
    );
  }
}

/// Paints the visible slice of a full-width capacity gradient, so the color at
/// the leading edge matches the fill level, plus a gloss on the upper half.
class _CapacityFillPainter extends CustomPainter {
  const _CapacityFillPainter({required this.fraction});

  final double fraction;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || fraction <= 0) return;
    final rect = Offset.zero & size;
    final fullTrack = Rect.fromLTWH(0, 0, size.width / fraction, size.height);
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.height / 2),
    );
    canvas.drawRRect(
      rrect,
      Paint()..shader = AsfGradients.capacity.createShader(fullTrack),
    );
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height * 0.48),
      Paint()..shader = AsfGradients.gelGloss.createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CapacityFillPainter oldDelegate) =>
      oldDelegate.fraction != fraction;
}
