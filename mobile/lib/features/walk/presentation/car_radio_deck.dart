import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/aero_hardware_key.dart';
import '../../../core/theme/widgets/aero_lcd_display.dart';
import '../../../core/theme/widgets/aero_rotary_knob.dart';
import '../../map/domain/db_color_scale.dart';
import '../../sensing/domain/rolling_db_window.dart';
import '../../settings/data/settings_repository.dart';

/// VFD numeral color for a level in dB: emerald in the green band, amber in
/// the yellow and orange bands, crimson in the red band ([DbColorScale]).
Color vfdLevelColor(double db) => switch (DbColorScale.bandFor(db)) {
  DbBand.green => AsfColors.phosphorEmerald,
  DbBand.yellow || DbBand.orange => AsfColors.amberPeak,
  DbBand.red => AsfColors.crimsonPulse,
};

/// Signed calibration label for the knob dial, e.g. `+1.5 dB` or `0.0 dB`.
String deckCalibrationLabel(double offsetDb) =>
    '${offsetDb > 0 ? '+' : ''}${offsetDb.toStringAsFixed(1)} dB';

/// Car-radio head unit for the Walk screen (AESTHETIC.md section 7.D items
/// 1 to 4): a brushed gunmetal faceplate with the calibration knob on the
/// left, the VFD readout well in the center and the transport keys on the
/// right.
///
/// Pure composition: the caller passes the values and callbacks. The three
/// transport keys always share one row with equal widths: under the knob
/// and readout below [wideBreakpoint], under the readout from it.
///
/// Keys latch like interlocked tape-deck keys:
///
/// | State   | START          | PAUSE         | STOP     |
/// |---------|----------------|---------------|----------|
/// | idle    | enabled, unlit | disabled      | disabled |
/// | running | lit, inert     | enabled       | enabled  |
/// | paused  | lit, inert     | enabled, lit  | enabled  |
class AeroCarRadioDeck extends StatelessWidget {
  const AeroCarRadioDeck({
    super.key,
    required this.calibrationOffset,
    required this.onCalibrationChanged,
    required this.onCalibrationReset,
    required this.stats,
    this.nowDb,
    required this.elapsed,
    required this.active,
    required this.paused,
    required this.onStart,
    required this.onPauseResume,
    required this.onStop,
    this.onKnobHeld,
  });

  /// Current microphone calibration offset in dB, shown on the knob.
  final double calibrationOffset;

  /// Called with the new snapped offset when the knob turns.
  final ValueChanged<double>? onCalibrationChanged;

  /// Called on a knob double-tap.
  final VoidCallback? onCalibrationReset;

  /// Latest windowed levels, or null before the first sample.
  final DbStats? stats;

  /// Instant level in dB, or null while idle (shown as `--`).
  final double? nowDb;

  /// Session timer text, e.g. `00:12:31`.
  final String elapsed;

  /// A walk session is open (running or paused).
  final bool active;

  /// The open walk is paused (by the user or for low battery); lights
  /// `PAUSE`. Ignored unless [active].
  final bool paused;

  /// Called by `START` while idle.
  final VoidCallback onStart;

  /// Called by `PAUSE` while [active]; the caller decides between pause
  /// and resume.
  final VoidCallback onPauseResume;

  /// Called by `STOP` while [active].
  final VoidCallback onStop;

  /// Called with true while a pointer is down on the knob and false when it
  /// lifts, so a parent scroll view can stop scrolling during a knob drag.
  final ValueChanged<bool>? onKnobHeld;

  /// Inner width from which the readout and keys sit beside the knob.
  static const double wideBreakpoint = 520;

  /// Key of the calibration knob.
  static const Key knobKey = ValueKey('walkDeck.knob');

  /// Key of the `START` transport key.
  static const Key startKey = ValueKey('walkDeck.start');

  /// Key of the `PAUSE` transport key.
  static const Key pauseKey = ValueKey('walkDeck.pause');

  /// Key of the `STOP` transport key.
  static const Key stopKey = ValueKey('walkDeck.stop');

  @override
  Widget build(BuildContext context) {
    return DeckFaceplate(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= wideBreakpoint;
          final knob = _knob(wide ? 120 : 100);
          final readout = DeckVfdReadout(
            stats: stats,
            nowDb: nowDb,
            elapsed: elapsed,
          );
          final keys = Row(
            children: _spaced([
              for (final key in _keys()) Expanded(child: key),
            ], const SizedBox(width: 10)),
          );
          if (wide) {
            return Row(
              children: [
                knob,
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [readout, const SizedBox(height: 12), keys],
                  ),
                ),
              ],
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  knob,
                  const SizedBox(width: 10),
                  Expanded(child: readout),
                ],
              ),
              const SizedBox(height: 12),
              keys,
            ],
          );
        },
      ),
    );
  }

  Widget _knob(double size) {
    final held = onKnobHeld;
    return Listener(
      onPointerDown: held == null ? null : (_) => held(true),
      onPointerUp: held == null ? null : (_) => held(false),
      onPointerCancel: held == null ? null : (_) => held(false),
      child: AeroRotaryKnob(
        key: knobKey,
        value: calibrationOffset,
        min: minMicCalibrationOffsetDb,
        max: maxMicCalibrationOffsetDb,
        step: micCalibrationOffsetStepDb,
        label: 'CAL',
        formatter: deckCalibrationLabel,
        onChanged: onCalibrationChanged,
        onReset: onCalibrationReset,
        size: size,
      ),
    );
  }

  /// [children] with [gap] between each pair.
  static List<Widget> _spaced(List<Widget> children, Widget gap) => [
    for (var i = 0; i < children.length; i++) ...[if (i > 0) gap, children[i]],
  ];

  static void _latched() {}

  /// `START`, `PAUSE` and `STOP` lit and enabled per the state table.
  List<Widget> _keys() {
    final pauseLit = active && paused;
    return [
      if (active)
        // A key with a null callback never lights, so the latched START
        // keeps a no-op callback for its LED and ignores pointers instead.
        // Its semantics report it as disabled and selected.
        Semantics(
          button: true,
          enabled: false,
          selected: true,
          label: 'START',
          child: ExcludeSemantics(
            child: IgnorePointer(
              child: AeroHardwareKey(
                key: startKey,
                icon: Icons.play_arrow,
                label: 'START',
                active: true,
                onPressed: _latched,
              ),
            ),
          ),
        )
      else
        AeroHardwareKey(
          key: startKey,
          icon: Icons.play_arrow,
          label: 'START',
          onPressed: onStart,
        ),
      AeroHardwareKey(
        key: pauseKey,
        icon: Icons.pause,
        label: 'PAUSE',
        active: pauseLit,
        ledColor: pauseLit ? AsfColors.amberPeak : AsfColors.crimsonPulse,
        onPressed: active ? onPauseResume : null,
      ),
      AeroHardwareKey(
        key: stopKey,
        icon: Icons.stop,
        label: 'STOP',
        onPressed: active ? onStop : null,
      ),
    ];
  }
}

/// VFD readout well of the deck: large `NOW` and `LEQ` numerals colored by
/// level, `MIN / MAX` and the session timer. `NOW` and `LEQ` share a row
/// when the well is at least [sideBySideWidth] wide and stack otherwise.
class DeckVfdReadout extends StatelessWidget {
  const DeckVfdReadout({
    super.key,
    required this.stats,
    required this.elapsed,
    this.nowDb,
  });

  /// Shown in place of a value before the first sample arrives.
  static const String placeholder = '--';

  /// Narrowest well that shows `NOW` and `LEQ` side by side.
  static const double sideBySideWidth = 240;

  final DbStats? stats;
  final String elapsed;

  /// Instant level in dB; null or non-finite shows [placeholder].
  final double? nowDb;

  static String _format(double db) => db.round().toString();

  static Widget _level(String label, double? db) {
    final valid = db != null && db.isFinite;
    return AeroLcdDisplay(
      label: label,
      value: valid ? _format(db) : placeholder,
      unit: 'dB',
      glowColor: valid ? vfdLevelColor(db) : AsfColors.textMuted,
      valueFontSize: 40,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final now = _level('NOW', nowDb);
    final leq = _level('LEQ', s?.leq);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= sideBySideWidth) {
              return Row(
                children: [
                  Expanded(child: now),
                  const SizedBox(width: 6),
                  Expanded(child: leq),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [now, const SizedBox(height: 6), leq],
            );
          },
        ),
        const SizedBox(height: 6),
        AeroLcdDisplay(
          label: 'MIN / MAX',
          value: s == null
              ? '$placeholder / $placeholder'
              : '${_format(s.min)} / ${_format(s.max)}',
          unit: 'dB',
          glowColor: AsfColors.phosphorEmerald,
          valueFontSize: 16,
        ),
        const SizedBox(height: 6),
        AeroLcdDisplay(
          label: 'TIME',
          value: elapsed,
          glowColor: AsfColors.amberPeak,
          valueFontSize: 18,
        ),
      ],
    );
  }
}

/// Head-unit faceplate shell (AESTHETIC.md 7.D.1): brushed gunmetal and
/// chrome with hex screws in the corners and a glossy acrylic lens
/// reflection across the top.
class DeckFaceplate extends StatelessWidget {
  const DeckFaceplate({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;

  /// Inner padding; keep at least 14 so the corner screws stay clear.
  final EdgeInsetsGeometry padding;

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
          painter: const _FaceplatePainter(),
          foregroundPainter: const _LensPainter(),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Brushed streaks, the top specular rim and the four corner hex screws.
class _FaceplatePainter extends CustomPainter {
  const _FaceplatePainter();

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
  bool shouldRepaint(_FaceplatePainter oldDelegate) => false;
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
