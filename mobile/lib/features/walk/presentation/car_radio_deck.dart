import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/aero_faceplate.dart';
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
/// 1 to 4): a brushed gunmetal faceplate holding, top to bottom,
///
/// 1. the `NOW` and `LEQ` VFDs side by side with equal widths
///    ([DeckVfdReadout]);
/// 2. the calibration knob on the left and the `MIN / MAX` VFD above the
///    `TIME` VFD on the right ([DeckSessionReadout]);
/// 3. the `START` key across the full width;
/// 4. the `PAUSE` and `STOP` keys side by side with equal widths.
///
/// The order is the same at every width and orientation; contents scale
/// down instead of wrapping. Pure composition: the caller passes the values
/// and callbacks.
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

  /// Smallest and largest knob diameter; the knob takes
  /// [knobWidthFraction] of the inner deck width between these bounds.
  static const double minKnobSize = 80;
  static const double maxKnobSize = 120;
  static const double knobWidthFraction = 0.32;

  /// Space between rows and between the cells of a row.
  static const double _rowGap = 12;
  static const double _cellGap = 10;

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
    return AeroFaceplate(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final knobSize = (constraints.maxWidth * knobWidthFraction)
              .clamp(minKnobSize, maxKnobSize)
              .toDouble();
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DeckVfdReadout(stats: stats, nowDb: nowDb),
              const SizedBox(height: _rowGap),
              Row(
                children: [
                  _knob(knobSize),
                  const SizedBox(width: _cellGap),
                  Expanded(
                    child: DeckSessionReadout(stats: stats, elapsed: elapsed),
                  ),
                ],
              ),
              const SizedBox(height: _rowGap),
              _startKey(),
              const SizedBox(height: _cellGap),
              Row(
                children: [
                  Expanded(child: _pauseKey()),
                  const SizedBox(width: _cellGap),
                  Expanded(child: _stopKey()),
                ],
              ),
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

  static void _latched() {}

  /// `START`: enabled and unlit while idle, lit and inert while [active].
  Widget _startKey() {
    if (!active) {
      return AeroHardwareKey(
        key: startKey,
        icon: Icons.play_arrow,
        label: 'START',
        onPressed: onStart,
      );
    }
    // A key with a null callback never lights, so the latched START keeps a
    // no-op callback for its LED and ignores pointers instead. Its semantics
    // report it as disabled and selected.
    return Semantics(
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
    );
  }

  /// `PAUSE`: enabled while [active], lit while [paused].
  Widget _pauseKey() {
    final lit = active && paused;
    return AeroHardwareKey(
      key: pauseKey,
      icon: Icons.pause,
      label: 'PAUSE',
      active: lit,
      ledColor: lit ? AsfColors.amberPeak : AsfColors.crimsonPulse,
      onPressed: active ? onPauseResume : null,
    );
  }

  /// `STOP`: enabled while [active].
  Widget _stopKey() => AeroHardwareKey(
    key: stopKey,
    icon: Icons.stop,
    label: 'STOP',
    onPressed: active ? onStop : null,
  );
}

/// Formats a level in dB as a whole number.
String _formatDb(double db) => db.round().toString();

/// Top VFD row of the deck: large `NOW` and `LEQ` numerals colored by level,
/// side by side with equal widths at every width (the numerals scale down).
class DeckVfdReadout extends StatelessWidget {
  const DeckVfdReadout({super.key, required this.stats, this.nowDb});

  /// Shown in place of a value before the first sample arrives.
  static const String placeholder = '--';

  final DbStats? stats;

  /// Instant level in dB; null or non-finite shows [placeholder].
  final double? nowDb;

  static Widget _level(String label, double? db) {
    final valid = db != null && db.isFinite;
    return AeroLcdDisplay(
      label: label,
      value: valid ? _formatDb(db) : placeholder,
      unit: 'dB',
      glowColor: valid ? vfdLevelColor(db) : AsfColors.textMuted,
      valueFontSize: 40,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: _level('NOW', nowDb)),
        const SizedBox(width: 6),
        Expanded(child: _level('LEQ', stats?.leq)),
      ],
    );
  }
}

/// Session VFDs beside the deck knob: `MIN / MAX` above the session timer.
class DeckSessionReadout extends StatelessWidget {
  const DeckSessionReadout({
    super.key,
    required this.stats,
    required this.elapsed,
  });

  final DbStats? stats;

  /// Session timer text, e.g. `00:12:31`.
  final String elapsed;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    const placeholder = DeckVfdReadout.placeholder;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AeroLcdDisplay(
          label: 'MIN / MAX',
          value: s == null
              ? '$placeholder / $placeholder'
              : '${_formatDb(s.min)} / ${_formatDb(s.max)}',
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
