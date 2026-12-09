import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/aero_background.dart';
import '../../../core/theme/widgets/aero_button_grid.dart';
import '../../../core/theme/widgets/aero_faceplate.dart';
import '../../../core/theme/widgets/aero_lcd_display.dart';
import '../../../core/theme/widgets/aero_spectrum_visualizer.dart';
import '../../../core/theme/widgets/aero_toggle.dart';
import '../../../core/theme/widgets/aero_top_bar.dart';
import '../../sensing/data/audio_providers.dart';
import '../../sensing/data/visualizer_providers.dart';
import '../../sensing/presentation/live_meter.dart';
import '../../settings/data/settings_repository.dart';
import 'car_radio_deck.dart';
import 'status_banner.dart';
import 'walk_controller.dart';

/// Records a walk on a car-radio deck (AESTHETIC.md 7.D): calibration knob,
/// VFD readout with the session timer, latching START / PAUSE / STOP keys, and
/// the LED visualizer faceplate: SPECTRUM / HISTORY toggles in two equal cells
/// on top, the visualizer, and the SAVED / REJECTED counters below it. In
/// landscape the deck is on the left and the visualizer faceplate on the
/// right.
class WalkScreen extends ConsumerStatefulWidget {
  const WalkScreen({super.key});

  /// Key of the SPECTRUM mode toggle.
  static const Key spectrumToggleKey = ValueKey('walk.visualizer.spectrum');

  /// Key of the HISTORY mode toggle.
  static const Key historyToggleKey = ValueKey('walk.visualizer.history');

  /// Widest the portrait column grows.
  static const double _maxContentWidth = 640;

  /// Notice shown once per walk when it starts.
  static const String startWarning =
      'For walking or cycling. Pause during train, car or bus rides; '
      'GPS errors grow at those speeds.';

  /// How long the [startWarning] snackbar stays up.
  static const Duration startWarningDuration = Duration(seconds: 6);

  @override
  ConsumerState<WalkScreen> createState() => _WalkScreenState();

  static String errorMessage(WalkError error) => switch (error) {
    WalkError.microphoneUnavailable => 'The microphone is unavailable.',
    WalkError.locationUnavailable => 'Could not get your location.',
    WalkError.permissionDenied =>
      'Microphone and location permissions are required.',
    WalkError.storageFailed => 'Could not save readings. The walk stopped.',
  };
}

class _WalkScreenState extends ConsumerState<WalkScreen> {
  /// True while a pointer is down on the knob. Scrolling is locked then, so
  /// a vertical knob drag turns the knob instead of scrolling the page.
  bool _knobHeld = false;

  void _setKnobHeld(bool held) {
    if (_knobHeld != held) setState(() => _knobHeld = held);
  }

  @override
  Widget build(BuildContext context) {
    // A new session id means a new walk: warn once about vehicle travel.
    ref.listen<int?>(walkControllerProvider.select((s) => s.sessionId), (
      previous,
      next,
    ) {
      if (next == null || next == previous) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(WalkScreen.startWarning),
            duration: WalkScreen.startWarningDuration,
          ),
        );
    });
    final walk = ref.watch(walkControllerProvider);
    final physics = _knobHeld ? const NeverScrollableScrollPhysics() : null;

    final deck = _Deck(walk: walk, onKnobHeld: _setKnobHeld);
    final error = walk.error;
    final controls = <Widget>[
      StatusBanner(walk: walk),
      deck,
      if (error != null) ...[
        const SizedBox(height: 12),
        Text(
          WalkScreen.errorMessage(error),
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AsfColors.crimsonPulse,
            fontWeight: FontWeight.w600,
            shadows: AsfShadows.text,
          ),
        ),
      ],
    ];

    return Scaffold(
      appBar: AeroTopBar(title: 'Walk receiver', status: _statusLed(walk)),
      body: AeroBackground(
        child: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final landscape = constraints.maxWidth > constraints.maxHeight;
              if (landscape) {
                return Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          physics: physics,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: controls,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: _VisualizerPanel(walk: walk)),
                    ],
                  ),
                );
              }
              return SingleChildScrollView(
                physics: physics,
                padding: const EdgeInsets.all(12),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: WalkScreen._maxContentWidth,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ...controls,
                        const SizedBox(height: 12),
                        _VisualizerPanel(walk: walk, height: 150),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  static Widget _statusLed(WalkState walk) {
    if (walk.isPausedForVehicle) {
      return const AeroStatusLed(label: 'VEHICLE', color: AsfColors.amberPeak);
    }
    if (walk.isPaused || walk.status == WalkStatus.pausedLowBattery) {
      return const AeroStatusLed(label: 'PAUSED', color: AsfColors.amberPeak);
    }
    if (walk.status == WalkStatus.running) {
      return const AeroStatusLed(label: 'MIC LIVE');
    }
    return const AeroStatusLed(label: 'MIC OFF', active: false);
  }
}

/// The faceplate bound to the walk controller, the live stats and the
/// calibration setting. Rebuilds every second while the timer runs.
class _Deck extends ConsumerWidget {
  const _Deck({required this.walk, required this.onKnobHeld});

  final WalkState walk;
  final ValueChanged<bool> onKnobHeld;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(walkControllerProvider.notifier);
    final stats = ref.watch(liveDbStatsProvider).asData?.value;
    final nowDb = ref.watch(liveNowDbProvider).asData?.value;
    final offset =
        ref.watch(micCalibrationOffsetProvider).value ??
        defaultMicCalibrationOffsetDb;
    void setOffset(double value) =>
        ref.read(micCalibrationOffsetProvider.notifier).setOffset(value);

    return _SecondTicker(
      // The timer is frozen during manual and vehicle pauses.
      running: walk.isActive && walk.pausedAt == null,
      builder: (context) => AeroCarRadioDeck(
        calibrationOffset: offset,
        onCalibrationChanged: setOffset,
        onCalibrationReset: () => setOffset(defaultMicCalibrationOffsetDb),
        onKnobHeld: onKnobHeld,
        stats: stats,
        nowDb: nowDb,
        elapsed: formatElapsed(
          walk.isActive
              ? walk.elapsedAt(ref.read(walkClockProvider)())
              : Duration.zero,
        ),
        active: walk.isActive,
        paused:
            walk.isPaused ||
            walk.isPausedForVehicle ||
            walk.status == WalkStatus.pausedLowBattery,
        onStart: controller.start,
        // PAUSE resumes a manual pause; from running, low battery or
        // vehicle pause it switches to a manual pause.
        onPauseResume: walk.isPaused ? controller.resume : controller.pause,
        onStop: controller.stop,
      ),
    );
  }
}

/// LED visualizer on a faceplate: the SPECTRUM / HISTORY toggles share the
/// full width as two equal cells above it and the SAVED / REJECTED counters
/// sit below it. The mode comes from Settings; the matching data provider
/// feeds the columns. Shows the idle pattern unless the walk is running.
///
/// With [height] the visualizer has that height; without it the panel fills
/// the available height (landscape).
class _VisualizerPanel extends ConsumerWidget {
  const _VisualizerPanel({required this.walk, this.height});

  final WalkState walk;
  final double? height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode =
        ref.watch(visualizerModeProvider).value ?? defaultVisualizerMode;
    final levels = switch (mode) {
      VisualizerMode.spectrum => ref.watch(spectrumBandsProvider),
      VisualizerMode.levelHistory => ref.watch(levelHistoryProvider),
    };
    void setMode(VisualizerMode next) =>
        ref.read(visualizerModeProvider.notifier).setMode(next);

    final visualizer = AeroSpectrumVisualizer(
      levels: levels,
      idle: walk.status != WalkStatus.running,
    );
    final h = height;
    return AeroFaceplate(
      child: Column(
        mainAxisSize: h == null ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AeroButtonGrid(
            rows: [
              [
                AeroToggle(
                  key: WalkScreen.spectrumToggleKey,
                  value: mode == VisualizerMode.spectrum,
                  label: 'SPECTRUM',
                  icon: Icons.equalizer,
                  onChanged: (_) => setMode(VisualizerMode.spectrum),
                ),
                AeroToggle(
                  key: WalkScreen.historyToggleKey,
                  value: mode == VisualizerMode.levelHistory,
                  label: 'HISTORY',
                  icon: Icons.show_chart,
                  onChanged: (_) => setMode(VisualizerMode.levelHistory),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (h == null)
            Expanded(child: visualizer)
          else
            SizedBox(height: h, child: visualizer),
          const SizedBox(height: 10),
          _Counters(saved: walk.saved, rejected: walk.rejected),
        ],
      ),
    );
  }
}

/// SAVED (emerald) and REJECTED (crimson) LCD counters.
class _Counters extends StatelessWidget {
  const _Counters({required this.saved, required this.rejected});

  final int saved;
  final int rejected;

  @override
  Widget build(BuildContext context) {
    // Equal heights: a long value scales down and would otherwise make its
    // display shorter than the other one.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: AeroLcdDisplay(
              label: 'SAVED',
              value: '$saved',
              glowColor: AsfColors.phosphorEmerald,
              valueFontSize: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: AeroLcdDisplay(
              label: 'REJECTED',
              value: '$rejected',
              glowColor: AsfColors.crimsonPulse,
              valueFontSize: 22,
            ),
          ),
        ],
      ),
    );
  }
}

/// Calls [builder] again every second while [running].
class _SecondTicker extends StatefulWidget {
  const _SecondTicker({required this.running, required this.builder});

  final bool running;
  final WidgetBuilder builder;

  @override
  State<_SecondTicker> createState() => _SecondTickerState();
}

class _SecondTickerState extends State<_SecondTicker> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(_SecondTicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _syncTimer() {
    if (widget.running) {
      _timer ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

/// Formats [d] as HH:MM:SS; negative durations show as zero.
String formatElapsed(Duration d) {
  final total = d.isNegative ? 0 : d.inSeconds;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(total ~/ 3600)}:${two(total % 3600 ~/ 60)}:${two(total % 60)}';
}
