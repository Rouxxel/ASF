import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../asf_theme.dart';
import '../tokens.dart';

/// Formats a knob value for the dial label and for accessibility.
typedef AeroKnobFormatter = String Function(double value);

/// Radial-brushed metal rotary knob with a Crimson Pulse halo, tick marks and
/// a value label on the dial (AESTHETIC.md section 7.D.2).
///
/// Turning:
/// - A drag that starts on the inner half of the knob (the cap) is a
///   vertical drag: up increases, down decreases. Dragging
///   [verticalDragExtent] pixels covers the full [min]..[max] range.
/// - A drag that starts on the outer ring is a circular drag: clockwise
///   increases. The full range maps to the dial's 270 degree sweep.
///
/// Values are snapped to [step] (counted from [min]) and clamped to
/// [min]..[max]. Each value change from a drag fires [onChanged] once and a
/// selection haptic tick. Double-tap calls [onReset].
///
/// Semantics expose an adjustable control whose increase/decrease actions
/// move the value by one [step].
///
/// The knob is controlled: it shows [value], and the parent must rebuild it
/// with the new value from [onChanged]. Inert when [onChanged] is null.
class AeroRotaryKnob extends StatefulWidget {
  const AeroRotaryKnob({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.onChanged,
    this.onReset,
    this.formatter,
    this.label,
    this.size = 120,
    this.verticalDragExtent = 200,
  }) : assert(min < max, 'min must be below max'),
       assert(step > 0, 'step must be positive'),
       assert(size > 0, 'size must be positive'),
       assert(verticalDragExtent > 0, 'verticalDragExtent must be positive');

  /// Current value. Values outside [min]..[max] are shown clamped.
  final double value;

  /// Lowest selectable value.
  final double min;

  /// Highest selectable value.
  final double max;

  /// Snap increment, counted from [min].
  final double step;

  /// Called with the new snapped value. Null makes the knob inert.
  final ValueChanged<double>? onChanged;

  /// Called on double-tap, e.g. to restore a default value.
  final VoidCallback? onReset;

  /// Formats the dial label and the semantics value. Defaults to a fixed
  /// number of decimals matching [step].
  final AeroKnobFormatter? formatter;

  /// Caption under the value on the dial and the semantics label.
  final String? label;

  /// Diameter of the knob in logical pixels.
  final double size;

  /// Vertical drag distance in logical pixels that covers the full range.
  final double verticalDragExtent;

  @override
  State<AeroRotaryKnob> createState() => _AeroRotaryKnobState();
}

/// Half of the dial sweep (135 degrees each side of 12 o'clock).
const double _halfSweep = math.pi * 3 / 4;

/// Inner fraction of the radius where a drag turns vertically.
const double _capFraction = 0.5;

/// Upper bound on painted tick marks; larger ranges paint every n-th step.
const int _maxTicks = 40;

class _AeroRotaryKnobState extends State<AeroRotaryKnob> {
  bool _circular = false;
  double _dragRaw = 0;
  double _lastEmitted = 0;
  double _lastAngle = 0;

  bool get _enabled => widget.onChanged != null;

  int get _stepCount =>
      ((widget.max - widget.min) / widget.step + 1e-9).floor();

  double _snap(double raw) {
    final clamped = raw.clamp(widget.min, widget.max);
    final index = ((clamped - widget.min) / widget.step).round().clamp(
      0,
      _stepCount,
    );
    return widget.min + index * widget.step;
  }

  double get _current => _snap(widget.value);

  String _format(double value) {
    final formatter = widget.formatter;
    if (formatter != null) return formatter(value);
    return value.toStringAsFixed(_decimalsFor(widget.step));
  }

  static int _decimalsFor(double step) {
    for (var d = 0; d < 3; d++) {
      final scaled = step * math.pow(10, d);
      if ((scaled - scaled.roundToDouble()).abs() < 1e-9) return d;
    }
    return 3;
  }

  /// Clockwise angle from 12 o'clock of [local] around the knob center.
  double _angleOf(Offset local) {
    final center = Offset(widget.size / 2, widget.size / 2);
    final d = local - center;
    return math.atan2(d.dx, -d.dy);
  }

  void _emit(double value) {
    if (value == _lastEmitted) return;
    _lastEmitted = value;
    widget.onChanged?.call(value);
  }

  void _onPanStart(DragStartDetails details) {
    final center = Offset(widget.size / 2, widget.size / 2);
    final distance = (details.localPosition - center).distance;
    _circular = distance >= widget.size / 2 * _capFraction;
    _lastAngle = _angleOf(details.localPosition);
    _dragRaw = _current;
    _lastEmitted = _current;
  }

  void _onPanUpdate(DragUpdateDetails details) {
    final range = widget.max - widget.min;
    double delta;
    if (_circular) {
      final angle = _angleOf(details.localPosition);
      var turn = angle - _lastAngle;
      if (turn > math.pi) turn -= 2 * math.pi;
      if (turn < -math.pi) turn += 2 * math.pi;
      _lastAngle = angle;
      delta = turn / (2 * _halfSweep) * range;
    } else {
      delta = -details.delta.dy / widget.verticalDragExtent * range;
    }
    _dragRaw = (_dragRaw + delta).clamp(widget.min, widget.max);
    final next = _snap(_dragRaw);
    if (next != _lastEmitted) {
      unawaited(HapticFeedback.selectionClick());
      _emit(next);
    }
  }

  void _nudge(int steps) {
    _lastEmitted = _current;
    _emit(_snap(_current + steps * widget.step));
  }

  @override
  Widget build(BuildContext context) {
    final value = _current;
    final range = widget.max - widget.min;
    final fraction = (value - widget.min) / range;
    final canIncrease = _enabled && value < widget.max;
    final canDecrease = _enabled && value > widget.min;
    final size = widget.size;
    final wellDiameter = size * 0.7 * 0.62;

    return Semantics(
      container: true,
      slider: true,
      enabled: _enabled,
      label: widget.label,
      value: _format(value),
      increasedValue: canIncrease ? _format(_snap(value + widget.step)) : null,
      decreasedValue: canDecrease ? _format(_snap(value - widget.step)) : null,
      onIncrease: canIncrease ? () => _nudge(1) : null,
      onDecrease: canDecrease ? () => _nudge(-1) : null,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onPanStart: _enabled ? _onPanStart : null,
        onPanUpdate: _enabled ? _onPanUpdate : null,
        onDoubleTap: _enabled ? widget.onReset : null,
        child: SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: _KnobPainter(
              fraction: fraction,
              enabled: _enabled,
              ticks: _stepCount,
            ),
            child: Center(
              child: SizedBox.square(
                dimension: wellDiameter * 0.82,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _format(value),
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          fontFamily: asfMonoFamily,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          fontSize: size * 0.14,
                          fontWeight: FontWeight.w600,
                          color: _enabled
                              ? AsfColors.textPrimary
                              : AsfColors.textMuted,
                          shadows: AsfShadows.text,
                        ),
                      ),
                      if (widget.label != null)
                        Text(
                          widget.label!,
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontFamily: asfMonoFamily,
                            fontSize: size * 0.075,
                            color: AsfColors.textMuted,
                            shadows: AsfShadows.text,
                          ),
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

class _KnobPainter extends CustomPainter {
  _KnobPainter({
    required this.fraction,
    required this.enabled,
    required this.ticks,
  });

  /// Position of the value in the range, 0..1.
  final double fraction;
  final bool enabled;

  /// Number of steps in the range.
  final int ticks;

  /// Canvas angle (radians from +x, clockwise) for a range fraction.
  static double _canvasAngle(double t) =>
      -_halfSweep + t * 2 * _halfSweep - math.pi / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final c = size.center(Offset.zero);
    final lit = enabled ? AsfColors.crimsonPulse : AsfColors.chromeLight;

    // Halo ring: dim track over the full sweep, glowing lit arc to the value.
    final haloRadius = r - 4;
    final haloRect = Rect.fromCircle(center: c, radius: haloRadius);
    final start = _canvasAngle(0);
    canvas.drawArc(
      haloRect,
      start,
      2 * _halfSweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = AsfColors.chromeDark,
    );
    if (enabled) {
      canvas.drawCircle(
        c,
        haloRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = AsfColors.crimsonPulse.withValues(alpha: 0.18)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
    }
    if (fraction > 0) {
      final sweep = fraction * 2 * _halfSweep;
      if (enabled) {
        canvas.drawArc(
          haloRect,
          start,
          sweep,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6
            ..strokeCap = StrokeCap.round
            ..color = AsfShadows.gelInnerGlowColor
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        );
      }
      canvas.drawArc(
        haloRect,
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = lit,
      );
    }

    // Tick marks: lit up to the value, majors at both ends and the middle.
    final stride = math.max(1, (ticks / _maxTicks).ceil());
    final tickOuter = r - 10;
    for (var i = 0; i <= ticks; i += stride) {
      final t = ticks == 0 ? 0.0 : i / ticks;
      final major = i == 0 || i == ticks || i * 2 == ticks;
      final a = _canvasAngle(t);
      final dir = Offset(math.cos(a), math.sin(a));
      final inner = tickOuter - (major ? 7 : 4);
      canvas.drawLine(
        c + dir * inner,
        c + dir * tickOuter,
        Paint()
          ..strokeWidth = major ? 1.6 : 1
          ..strokeCap = StrokeCap.round
          ..color = t <= fraction + 1e-9
              ? lit.withValues(alpha: 0.9)
              : AsfColors.textMuted.withValues(alpha: 0.45),
      );
    }

    // Dial body: drop shadow, conic radial-brushed metal, rim and gloss.
    final dialRadius = r * 0.7;
    final dialRect = Rect.fromCircle(center: c, radius: dialRadius);
    canvas.drawCircle(
      c + const Offset(0, 3),
      dialRadius,
      Paint()
        ..color = AsfColors.black.withValues(alpha: 0.85)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawCircle(
      c,
      dialRadius,
      Paint()
        ..shader = const SweepGradient(
          colors: [
            AsfColors.chromeLight,
            AsfColors.chromeDark,
            AsfColors.chromeMid,
            AsfColors.chromeLight,
            AsfColors.chromeDark,
            AsfColors.chromeMid,
            AsfColors.chromeLight,
          ],
        ).createShader(dialRect),
    );
    final streak = Paint()
      ..strokeWidth = 0.6
      ..color = AsfColors.brushedStreak;
    for (var deg = 0; deg < 360; deg += 4) {
      final a = deg * math.pi / 180;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        c + dir * (dialRadius * 0.2),
        c + dir * (dialRadius * 0.97),
        streak,
      );
    }
    canvas.drawCircle(
      c,
      dialRadius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.55),
          radius: 0.8,
          colors: [AsfColors.glossTop, AsfColors.glossTop.withValues(alpha: 0)],
        ).createShader(dialRect),
    );
    canvas.drawCircle(
      c,
      dialRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AsfColors.specularRim, AsfColors.crimsonRim],
        ).createShader(dialRect),
    );

    // Recessed well behind the value label, with a top inner shadow.
    final wellRadius = dialRadius * 0.62;
    final wellRect = Rect.fromCircle(center: c, radius: wellRadius);
    canvas.drawCircle(
      c,
      wellRadius,
      Paint()..shader = AsfGradients.vfdWell.createShader(wellRect),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(wellRect));
    canvas.drawCircle(
      c + const Offset(0, 2),
      wellRadius + 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = AsfColors.black.withValues(alpha: 0.9)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.restore();
    canvas.drawCircle(
      c,
      wellRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = AsfColors.chromeDark,
    );

    // Pointer notch on the dial edge at the value angle.
    final a = _canvasAngle(fraction);
    final dir = Offset(math.cos(a), math.sin(a));
    final p1 = c + dir * (dialRadius * 0.74);
    final p2 = c + dir * (dialRadius * 0.93);
    if (enabled) {
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..color = AsfShadows.gelInnerGlowColor
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
    }
    canvas.drawLine(
      p1,
      p2,
      Paint()
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..color = enabled ? AsfColors.crimsonPulse : AsfColors.textMuted,
    );
  }

  @override
  bool shouldRepaint(_KnobPainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.enabled != enabled ||
      oldDelegate.ticks != ticks;
}
