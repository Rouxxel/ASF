import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/aero_background.dart';
import '../../../core/theme/widgets/aero_rotary_knob.dart';
import '../../../core/theme/widgets/aero_toggle.dart';
import '../../../core/theme/widgets/aero_top_bar.dart';
import '../../../core/theme/widgets/gel_button.dart';
import '../../../core/theme/widgets/glass_panel.dart';
import '../data/settings_repository.dart';

String thresholdLabel(int bytes) => bytes >= bytesPerGb
    ? '${bytes ~/ bytesPerGb} GB'
    : '${bytes ~/ bytesPerMb} MB';

/// Signed calibration offset label, e.g. `+1.5 dB`, `0.0 dB`, `-3.0 dB`.
String calibrationLabel(double offsetDb) =>
    '${offsetDb > 0 ? '+' : ''}${offsetDb.toStringAsFixed(1)} dB';

/// Display name of a visualizer mode.
String visualizerModeLabel(VisualizerMode mode) => switch (mode) {
  VisualizerMode.spectrum => 'Spectrum',
  VisualizerMode.levelHistory => 'Level history',
};

/// App settings: storage threshold, microphone calibration, visualizer mode
/// and About information.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  /// Key of the calibration knob.
  static const Key calibrationKnobKey = ValueKey('settings.calibrationKnob');

  /// Key of the calibration reset button.
  static const Key calibrationResetKey = ValueKey('settings.calibrationReset');

  /// Key of the brand mark in the About card.
  static const Key brandMarkKey = ValueKey('settings.brandMark');

  /// Brand mark image shown in the About card.
  static const String brandMarkAsset = 'assets/images/asf_init_icon.png';

  /// Widest the settings column grows (landscape and tablets).
  static const double _maxContentWidth = 600;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  /// True while a pointer is down on the knob. The page scroll is locked
  /// then, so a vertical knob drag turns the knob instead of scrolling.
  bool _knobHeld = false;

  void _setKnobHeld(bool held) {
    if (_knobHeld != held) setState(() => _knobHeld = held);
  }

  @override
  Widget build(BuildContext context) {
    final threshold =
        ref.watch(storageThresholdBytesProvider).value ??
        defaultStorageThresholdBytes;
    final offset =
        ref.watch(micCalibrationOffsetProvider).value ??
        defaultMicCalibrationOffsetDb;
    final mode =
        ref.watch(visualizerModeProvider).value ?? defaultVisualizerMode;

    void setOffset(double value) =>
        ref.read(micCalibrationOffsetProvider.notifier).setOffset(value);

    return Scaffold(
      appBar: const AeroTopBar(title: 'Settings'),
      body: AeroBackground(
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            physics: _knobHeld ? const NeverScrollableScrollPhysics() : null,
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: SettingsScreen._maxContentWidth,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Section(
                      title: 'Storage threshold',
                      subtitle: 'Warn when 3D scans use more than this.',
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final option in storageThresholdOptions)
                            AeroToggle(
                              key: ValueKey('threshold-$option'),
                              value: option == threshold,
                              label: thresholdLabel(option),
                              onChanged: (_) => ref
                                  .read(storageThresholdBytesProvider.notifier)
                                  .setThreshold(option),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _Section(
                      title: 'Microphone calibration',
                      subtitle:
                          'Offset added to every measured level. Turn the '
                          'knob or drag it up and down; double-tap resets.',
                      child: Column(
                        children: [
                          Listener(
                            onPointerDown: (_) => _setKnobHeld(true),
                            onPointerUp: (_) => _setKnobHeld(false),
                            onPointerCancel: (_) => _setKnobHeld(false),
                            child: AeroRotaryKnob(
                              key: SettingsScreen.calibrationKnobKey,
                              value: offset,
                              min: minMicCalibrationOffsetDb,
                              max: maxMicCalibrationOffsetDb,
                              step: micCalibrationOffsetStepDb,
                              label: 'OFFSET',
                              formatter: calibrationLabel,
                              onChanged: setOffset,
                              onReset: () =>
                                  setOffset(defaultMicCalibrationOffsetDb),
                            ),
                          ),
                          const SizedBox(height: 12),
                          GelButton(
                            key: SettingsScreen.calibrationResetKey,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 10,
                            ),
                            onPressed: offset == defaultMicCalibrationOffsetDb
                                ? null
                                : () =>
                                      setOffset(defaultMicCalibrationOffsetDb),
                            child: const _SingleLine('Reset to 0 dB'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _Section(
                      title: 'Visualizer mode',
                      subtitle: 'How the Walk screen draws the live audio.',
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final option in VisualizerMode.values)
                            AeroToggle(
                              key: ValueKey('visualizer-${option.name}'),
                              value: option == mode,
                              label: visualizerModeLabel(option),
                              icon: option == VisualizerMode.spectrum
                                  ? Icons.equalizer
                                  : Icons.show_chart,
                              onChanged: (_) => ref
                                  .read(visualizerModeProvider.notifier)
                                  .setMode(option),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const _AboutCard(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Glass section with a heading, a muted helper line and its controls.
class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: textTheme.titleMedium?.copyWith(
                color: AsfColors.textPrimary,
                shadows: AsfShadows.text,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: textTheme.bodySmall?.copyWith(color: AsfColors.textMuted),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// About card: brand mark, map attribution, asset provenance and licenses.
class _AboutCard extends StatelessWidget {
  const _AboutCard();

  static const double _markSize = 64;
  static const double _bezel = 3;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodySmall?.copyWith(color: AsfColors.textMuted);
    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Circular chrome bezel around the brand mark.
              Container(
                key: SettingsScreen.brandMarkKey,
                width: _markSize,
                height: _markSize,
                padding: const EdgeInsets.all(_bezel),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AsfGradients.liquidChrome,
                  boxShadow: AsfShadows.depth,
                ),
                child: ClipOval(
                  child: Image.asset(
                    SettingsScreen.brandMarkAsset,
                    fit: BoxFit.cover,
                    semanticLabel: 'Acoustic Spot Finder logo',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'About',
                        style: textTheme.titleMedium?.copyWith(
                          color: AsfColors.textPrimary,
                          shadows: AsfShadows.text,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Acoustic Spot Finder',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: muted,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Map data \u00a9 OpenStreetMap contributors',
            style: textTheme.bodyMedium?.copyWith(color: AsfColors.textPrimary),
          ),
          const SizedBox(height: 8),
          Text(
            'App artwork was generated with Google Gemini and processed for '
            'the app. Provenance and licensing notes are in '
            'documentation/ASSETS.md.',
            style: muted,
          ),
          const SizedBox(height: 12),
          GelButton(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            onPressed: () => showLicensePage(context: context),
            child: const _SingleLine('Open-source licenses'),
          ),
        ],
      ),
    );
  }
}

/// Button label that never wraps: scales down to fit instead.
class _SingleLine extends StatelessWidget {
  const _SingleLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, maxLines: 1, softWrap: false),
    );
  }
}
