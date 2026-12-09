import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/aero_background.dart';
import '../../../core/theme/widgets/aero_button_grid.dart';
import '../../../core/theme/widgets/aero_hardware_key.dart';
import '../../../core/theme/widgets/aero_rotary_knob.dart';
import '../../../core/theme/widgets/aero_slider.dart';
import '../../../core/theme/widgets/aero_toggle.dart';
import '../../../core/theme/widgets/aero_top_bar.dart';
import '../../../core/theme/widgets/gel_button.dart';
import '../../../core/theme/widgets/glass_panel.dart';
import '../../map/domain/db_color_scale.dart';
import '../../map/domain/map_palette.dart';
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

/// Display name of the custom color slot for [band].
String mapBandSlotLabel(DbBand band) => switch (band) {
  DbBand.green => 'Quiet',
  DbBand.yellow => 'Moderate',
  DbBand.orange => 'Loud',
  DbBand.red => 'Very loud',
};

/// dB range of [band], e.g. `< 45`, `45-65`, `80+`.
String mapBandRangeLabel(DbBand band) {
  String db(double v) => v.toStringAsFixed(0);
  return switch (band) {
    DbBand.green => '< ${db(DbColorScale.yellowFrom)}',
    DbBand.yellow =>
      '${db(DbColorScale.yellowFrom)}-${db(DbColorScale.orangeFrom)}',
    DbBand.orange =>
      '${db(DbColorScale.orangeFrom)}-${db(DbColorScale.redFrom)}',
    DbBand.red => '${db(DbColorScale.redFrom)}+',
  };
}

/// Saturation of the hue slider colors and the bright swatch row.
const double mapSwatchSaturation = 0.85;

/// Value (brightness) of the hue slider colors and the bright swatch row.
const double mapSwatchValue = 1.0;

/// Color the hue slider produces for [hue] (0 to 360 degrees).
Color mapHueColor(double hue) => HSVColor.fromAHSV(
  1,
  hue.clamp(0, 360) % 360,
  mapSwatchSaturation,
  mapSwatchValue,
).toColor();

/// Swatch grid of the custom color sheet: 12 hues 30 degrees apart, each as
/// a bright color (the hue slider's saturation and value) and a deep one.
final List<Color> mapColorSwatches = List.unmodifiable([
  for (final (saturation, value) in const [
    (mapSwatchSaturation, mapSwatchValue),
    (0.9, 0.6),
  ])
    for (var hue = 0.0; hue < 360; hue += 30)
      HSVColor.fromAHSV(1, hue, saturation, value).toColor(),
]);

/// App settings: storage threshold, microphone calibration, visualizer mode,
/// map colors and About information.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  /// Key of the calibration knob.
  static const Key calibrationKnobKey = ValueKey('settings.calibrationKnob');

  /// Key of the calibration reset button.
  static const Key calibrationResetKey = ValueKey('settings.calibrationReset');

  /// Key of the storage threshold pill grid.
  static const Key thresholdGridKey = ValueKey('settings.thresholdGrid');

  /// Key of the map preset pill grid.
  static const Key mapPresetGridKey = ValueKey('settings.mapPresetGrid');

  /// Key of the "Open-source licenses" button in the About card.
  static const Key licensesKey = ValueKey('settings.licenses');

  /// Key of the brand mark in the About card.
  static const Key brandMarkKey = ValueKey('settings.brandMark');

  /// Brand mark image shown in the About card.
  static const String brandMarkAsset = 'assets/images/asf_init_icon.png';

  /// Key of the pill selecting map palette [preset].
  static Key mapPresetKey(MapPalettePreset preset) =>
      ValueKey('settings.mapPreset.${preset.id}');

  /// Key of the custom color slot for [band].
  static Key mapSlotKey(DbBand band) =>
      ValueKey('settings.mapSlot.${band.name}');

  /// Key of the live preview strip.
  static const Key mapPreviewKey = ValueKey('settings.mapPreview');

  /// Key of the "Reset to default" key of the map colors section.
  static const Key mapResetKey = ValueKey('settings.mapReset');

  /// Key of swatch [index] in the custom color sheet ([mapColorSwatches]).
  static Key mapSwatchKey(int index) => ValueKey('settings.mapSwatch.$index');

  /// Key of the hue slider in the custom color sheet.
  static const Key mapHueSliderKey = ValueKey('settings.mapHue');

  /// Key of the Apply key in the custom color sheet.
  static const Key mapApplyKey = ValueKey('settings.mapApply');

  /// Key of the Cancel key in the custom color sheet.
  static const Key mapCancelKey = ValueKey('settings.mapCancel');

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
                      title: 'STORAGE THRESHOLD',
                      subtitle: 'Warn when 3D scans use more than this.',
                      child: AeroButtonGrid(
                        key: SettingsScreen.thresholdGridKey,
                        rows: AeroButtonGrid.chunk([
                          for (final option in storageThresholdOptions)
                            AeroToggle(
                              key: ValueKey('threshold-$option'),
                              value: option == threshold,
                              label: thresholdLabel(option),
                              onChanged: (_) => ref
                                  .read(storageThresholdBytesProvider.notifier)
                                  .setThreshold(option),
                            ),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _Section(
                      title: 'MICROPHONE CALIBRATION',
                      subtitle:
                          'Offset added to every measured level. Turn the '
                          'knob or drag it up and down; double-tap resets.',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Listener(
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
                          ),
                          const SizedBox(height: 12),
                          _WideGelButton(
                            key: SettingsScreen.calibrationResetKey,
                            label: 'Reset to 0 dB',
                            onPressed: offset == defaultMicCalibrationOffsetDb
                                ? null
                                : () =>
                                      setOffset(defaultMicCalibrationOffsetDb),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _Section(
                      title: 'VISUALIZER MODE',
                      subtitle: 'How the Walk screen draws the live audio.',
                      child: AeroButtonGrid(
                        rows: AeroButtonGrid.chunk([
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
                        ]),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const _MapColorsSection(),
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

/// MAP COLORS section: palette presets, a live preview of the active palette,
/// the four custom color slots and a reset key.
class _MapColorsSection extends ConsumerWidget {
  const _MapColorsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(mapPaletteSettingsProvider).value ??
        defaultMapPaletteSettings;
    final palette = ref.watch(mapPaletteProvider);
    final notifier = ref.read(mapPaletteSettingsProvider.notifier);
    final label = Theme.of(context).textTheme.labelLarge
        ?.copyWith(color: AsfColors.textPrimary, shadows: AsfShadows.text);

    Future<void> editSlot(DbBand band) async {
      final picked = await _showMapColorSheet(
        context,
        band: band,
        initial: settings.custom.colorForBand(band),
      );
      if (picked != null) await notifier.setCustomColor(band, picked);
    }

    return _Section(
      title: 'MAP COLORS',
      subtitle: 'Applies to the heatmap and dots on Map Radar.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PresetGrid(
            selected: settings.preset,
            custom: settings.custom,
            onSelected: notifier.setPreset,
          ),
          const SizedBox(height: 16),
          _PalettePreview(key: SettingsScreen.mapPreviewKey, palette: palette),
          const SizedBox(height: 16),
          _SingleLine('Custom colors', style: label),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final band in DbBand.values) ...[
                if (band != DbBand.values.first) const SizedBox(width: 8),
                Expanded(
                  child: AeroHardwareKey(
                    key: SettingsScreen.mapSlotKey(band),
                    icon: Icons.square_rounded,
                    label: mapBandSlotLabel(band).toUpperCase(),
                    ledColor: settings.custom.colorForBand(band),
                    active: settings.preset == MapPalettePreset.custom,
                    onPressed: () => editSlot(band),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          AeroHardwareKey(
            key: SettingsScreen.mapResetKey,
            icon: Icons.restart_alt,
            label: 'RESET TO DEFAULT',
            onPressed: settings == defaultMapPaletteSettings
                ? null
                : notifier.resetToDefault,
          ),
        ],
      ),
    );
  }
}

/// Preset pills in the shared two-column grid, each with a strip of its
/// four colors.
class _PresetGrid extends StatelessWidget {
  const _PresetGrid({
    required this.selected,
    required this.custom,
    required this.onSelected,
  });

  final MapPalettePreset selected;

  /// Colors shown on the Custom pill.
  final MapPalette custom;

  final ValueChanged<MapPalettePreset> onSelected;

  @override
  Widget build(BuildContext context) {
    return AeroButtonGrid(
      key: SettingsScreen.mapPresetGridKey,
      rows: AeroButtonGrid.chunk([
        for (final preset in MapPalettePreset.values)
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AeroToggle(
                key: SettingsScreen.mapPresetKey(preset),
                value: preset == selected,
                label: preset.label,
                onChanged: (_) => onSelected(preset),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: _SwatchStrip(
                  colors: (preset.palette ?? custom).colors,
                  height: 5,
                ),
              ),
            ],
          ),
      ]),
    );
  }
}

/// Live preview of the active palette: Quiet to Loud with the band ranges.
class _PalettePreview extends StatelessWidget {
  const _PalettePreview({super.key, required this.palette});

  final MapPalette palette;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: AsfColors.textMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: _SingleLine('Quiet', style: muted),
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: _SingleLine('Loud', style: muted),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        _SwatchStrip(colors: palette.colors, height: 14),
        const SizedBox(height: 4),
        Row(
          children: [
            for (final band in DbBand.values)
              Expanded(
                child: Center(
                  child: _SingleLine(mapBandRangeLabel(band), style: muted),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Horizontal strip of equal color segments in a chrome rim.
class _SwatchStrip extends StatelessWidget {
  const _SwatchStrip({required this.colors, required this.height});

  final List<Color> colors;
  final double height;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(height / 2);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: AsfColors.chromeLight, width: 0.5),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: SizedBox(
          height: height,
          child: Row(
            children: [
              for (final color in colors)
                Expanded(child: ColoredBox(color: color)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the custom color sheet for [band]. Resolves to the picked color, or
/// null when cancelled.
Future<Color?> _showMapColorSheet(
  BuildContext context, {
  required DbBand band,
  required Color initial,
}) {
  return showModalBottomSheet<Color>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor: AsfColors.black.withValues(alpha: 0),
    builder: (_) => _MapColorSheet(band: band, initial: initial),
  );
}

/// Glass sheet with the swatch grid and a hue slider for one custom slot.
class _MapColorSheet extends StatefulWidget {
  const _MapColorSheet({required this.band, required this.initial});

  final DbBand band;
  final Color initial;

  @override
  State<_MapColorSheet> createState() => _MapColorSheetState();
}

class _MapColorSheetState extends State<_MapColorSheet> {
  static const double _maxWidth = 560;

  late Color _color = widget.initial;
  late double _hue = HSVColor.fromColor(widget.initial).hue;

  void _pick(Color color) => setState(() {
    _color = color;
    _hue = HSVColor.fromColor(color).hue;
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final title = '${mapBandSlotLabel(widget.band)} color';
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxWidth),
            child: GlassPanel(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: _SingleLine(
                                title,
                                style: textTheme.titleMedium?.copyWith(
                                  color: AsfColors.textPrimary,
                                  shadows: AsfShadows.text,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 48,
                          child: _SwatchStrip(colors: [_color], height: 24),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        for (var i = 0; i < mapColorSwatches.length; i++)
                          _Swatch(
                            key: SettingsScreen.mapSwatchKey(i),
                            index: i,
                            color: mapColorSwatches[i],
                            selected:
                                mapColorSwatches[i].toARGB32() ==
                                _color.toARGB32(),
                            onTap: () => _pick(mapColorSwatches[i]),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _SingleLine(
                      'Hue',
                      style: textTheme.bodySmall?.copyWith(
                        color: AsfColors.textMuted,
                      ),
                    ),
                    AeroSlider(
                      key: SettingsScreen.mapHueSliderKey,
                      value: _hue,
                      max: 360,
                      onChanged: (hue) => setState(() {
                        _hue = hue;
                        _color = mapHueColor(hue);
                      }),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: AeroHardwareKey(
                            key: SettingsScreen.mapCancelKey,
                            icon: Icons.close,
                            label: 'CANCEL',
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: AeroHardwareKey(
                            key: SettingsScreen.mapApplyKey,
                            icon: Icons.check,
                            label: 'APPLY',
                            active: true,
                            ledColor: _color,
                            onPressed: () => Navigator.of(context).pop(_color),
                          ),
                        ),
                      ],
                    ),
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

/// One tappable color in the swatch grid; ringed when [selected].
class _Swatch extends StatelessWidget {
  const _Swatch({
    super.key,
    required this.index,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final int index;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  static const double size = 36;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Color ${index + 1}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: AsfDurations.press,
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.all(Radius.circular(8)),
            border: Border.all(
              color: selected ? AsfColors.specularWhite : AsfColors.chromeLight,
              width: selected ? 2 : 1,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.7),
                      blurRadius: 8,
                    ),
                  ]
                : const [],
          ),
        ),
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
                        'ABOUT',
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
          _WideGelButton(
            key: SettingsScreen.licensesKey,
            label: 'Open-source licenses',
            onPressed: () => showLicensePage(context: context),
          ),
        ],
      ),
    );
  }
}

/// [GelButton] spanning the full width, its label centred on one line.
class _WideGelButton extends StatelessWidget {
  const _WideGelButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: GelButton(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        onPressed: onPressed,
        // GelButton shrink-wraps its label; the Center stretches it across
        // the button so the label sits in the middle.
        child: Center(heightFactor: 1, child: _SingleLine(label)),
      ),
    );
  }
}

/// Button label that never wraps: scales down to fit instead.
class _SingleLine extends StatelessWidget {
  const _SingleLine(this.text, {this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, maxLines: 1, softWrap: false, style: style),
    );
  }
}
