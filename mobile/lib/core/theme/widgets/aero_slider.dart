import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../asf_theme.dart';
import '../tokens.dart';

/// Hardware slider (AESTHETIC.md section 7.E): a recessed chrome track with a
/// glowing crimson LED fill and a gel thumb.
///
/// The API mirrors [Slider]. Unlike [Slider], a [value] outside [min]..[max]
/// is clamped instead of asserting, so stale persisted values still render.
/// Inert (and drawn dimmed) when [onChanged] is null. [label] is shown in a
/// value indicator while dragging.
class AeroSlider extends StatelessWidget {
  const AeroSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
    this.min = 0.0,
    this.max = 1.0,
    this.divisions,
    this.label,
    this.semanticFormatterCallback,
    this.focusNode,
    this.autofocus = false,
  }) : assert(min <= max),
       assert(divisions == null || divisions > 0);

  final double value;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeStart;
  final ValueChanged<double>? onChangeEnd;
  final double min;
  final double max;
  final int? divisions;
  final String? label;
  final SemanticFormatterCallback? semanticFormatterCallback;
  final FocusNode? focusNode;
  final bool autofocus;

  /// Height of the recessed track well.
  static const double trackHeight = 8;

  /// Radius of the gel thumb.
  static const double thumbRadius = 11;

  @override
  Widget build(BuildContext context) {
    final theme = SliderTheme.of(context).copyWith(
      trackHeight: trackHeight,
      trackShape: const _AeroSliderTrackShape(),
      thumbShape: const _AeroSliderThumbShape(),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 22),
      tickMarkShape: const RoundSliderTickMarkShape(tickMarkRadius: 1.5),
      valueIndicatorShape: const RoundedRectSliderValueIndicatorShape(),
      showValueIndicator: label == null
          ? ShowValueIndicator.never
          : ShowValueIndicator.onDrag,
      activeTrackColor: AsfColors.crimsonPulse,
      inactiveTrackColor: AsfColors.chromeDark,
      disabledActiveTrackColor: AsfColors.chromeLight,
      disabledInactiveTrackColor: AsfColors.chromeDark,
      thumbColor: AsfColors.crimsonPulse,
      disabledThumbColor: AsfColors.chromeMid,
      overlayColor: AsfColors.crimsonOverlay,
      activeTickMarkColor: AsfColors.glossTop,
      inactiveTickMarkColor: AsfColors.chromeLight,
      disabledActiveTickMarkColor: AsfColors.chromeMid,
      disabledInactiveTickMarkColor: AsfColors.chromeMid,
      valueIndicatorColor: AsfColors.bloodLacquer,
      valueIndicatorTextStyle: const TextStyle(
        fontFamily: asfMonoFamily,
        color: AsfColors.textPrimary,
        shadows: AsfShadows.text,
      ),
    );
    return SliderTheme(
      data: theme,
      child: Slider(
        value: value.clamp(min, max).toDouble(),
        onChanged: onChanged,
        onChangeStart: onChangeStart,
        onChangeEnd: onChangeEnd,
        min: min,
        max: max,
        divisions: divisions,
        label: label,
        semanticFormatterCallback: semanticFormatterCallback,
        focusNode: focusNode,
        autofocus: autofocus,
      ),
    );
  }
}

/// Chrome bezel around a recessed well, with a glowing LED fill on the
/// active segment.
class _AeroSliderTrackShape extends SliderTrackShape with BaseSliderTrackShape {
  const _AeroSliderTrackShape();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    if (rect.height <= 0 || rect.width <= 0) return;
    final canvas = context.canvas;

    // Liquid chrome bezel.
    final bezel = rect.inflate(2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bezel, Radius.circular(bezel.height / 2)),
      Paint()..shader = AsfGradients.liquidChrome.createShader(bezel),
    );

    // Recessed well with a darker top edge.
    final well = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.height / 2),
    );
    canvas.drawRRect(
      well,
      Paint()..shader = AsfGradients.vfdWell.createShader(rect),
    );

    // LED fill from the start edge to the thumb.
    final ltr = textDirection == TextDirection.ltr;
    final fillRect = Rect.fromLTRB(
      ltr ? rect.left : thumbCenter.dx.clamp(rect.left, rect.right),
      rect.top,
      ltr ? thumbCenter.dx.clamp(rect.left, rect.right) : rect.right,
      rect.bottom,
    );
    if (fillRect.width <= 0) return;
    final enabled = enableAnimation.value;
    final fillColor = Color.lerp(
      sliderTheme.disabledActiveTrackColor,
      sliderTheme.activeTrackColor,
      enabled,
    )!;
    final fill = RRect.fromRectAndRadius(
      fillRect,
      Radius.circular(rect.height / 2),
    );
    if (enabled > 0) {
      canvas.drawRRect(
        fill,
        Paint()
          ..color = AsfShadows.gelBloom.first.color.withValues(
            alpha: AsfShadows.gelBloom.first.color.a * enabled,
          )
          ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 6),
      );
    }
    canvas.drawRRect(fill, Paint()..color = fillColor);
    // Gloss on the upper half of the LED fill.
    final glossRect = Rect.fromLTRB(
      fillRect.left,
      fillRect.top,
      fillRect.right,
      fillRect.top + fillRect.height * 0.48,
    );
    canvas.save();
    canvas.clipRRect(fill);
    canvas.drawRect(
      glossRect,
      Paint()..shader = AsfGradients.gelGloss.createShader(fillRect),
    );
    canvas.restore();
  }
}

/// Gel sphere thumb with a crimson bloom that intensifies while dragging.
class _AeroSliderThumbShape extends SliderComponentShape {
  const _AeroSliderThumbShape();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size.fromRadius(AeroSlider.thumbRadius);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas;
    const r = AeroSlider.thumbRadius;
    final enabled = enableAnimation.value;
    final active = activationAnimation.value;

    if (enabled > 0) {
      final bloom = AsfShadows.gelBloom.first;
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = bloom.color.withValues(
            alpha: bloom.color.a * enabled * (0.6 + 0.4 * active),
          )
          ..maskFilter = MaskFilter.blur(
            BlurStyle.outer,
            ui.Shadow.convertRadiusToSigma(bloom.blurRadius * (1 + active)),
          ),
      );
    }

    final body = Rect.fromCircle(center: center, radius: r);
    final fill = Color.lerp(
      sliderTheme.disabledThumbColor,
      sliderTheme.thumbColor,
      enabled,
    )!;
    canvas.drawCircle(center, r, Paint()..color = fill);

    canvas.save();
    canvas.clipPath(Path()..addOval(body));
    // Inner glow: a blurred stroke clipped to the sphere.
    if (enabled > 0) {
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = AsfShadows.gelInnerGlowColor.withValues(
            alpha: AsfShadows.gelInnerGlowColor.a * enabled,
          )
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            ui.Shadow.convertRadiusToSigma(AsfShadows.gelInnerGlowBlur / 2),
          ),
      );
    }
    // Curved gloss over the top 48%.
    canvas.drawRect(
      Rect.fromLTWH(body.left, body.top, body.width, body.height * 0.48),
      Paint()..shader = AsfGradients.gelGloss.createShader(body),
    );
    canvas.restore();

    // Specular rim.
    canvas.drawCircle(
      center,
      r - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = AsfColors.specularRim,
    );
  }
}
