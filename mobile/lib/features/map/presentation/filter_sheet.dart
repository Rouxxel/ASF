import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/aero_segmented_switch.dart';
import '../../../core/theme/widgets/aero_slider.dart';
import '../../../core/theme/widgets/aero_toggle.dart';
import '../../../core/theme/widgets/gel_button.dart';
import '../../../core/theme/widgets/glass_panel.dart';
import '../../../core/theme/widgets/led_readout.dart';
import '../../settings/data/settings_repository.dart';
import '../../spots/domain/spot_tag.dart';
import '../domain/map_filter.dart';
import 'filter_providers.dart';

/// Lowest value of the max dB slider.
const double filterMinDb = 30;

/// Highest value of the max dB slider. At this value the limit is off.
const double filterMaxDb = 100;

/// Opens the filter sheet as a modal bottom sheet.
Future<void> showFilterSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor: AsfColors.black.withValues(alpha: 0),
    builder: (_) => const FilterSheet(),
  );
}

String _windowLabel(TimeWindow window) => switch (window) {
  TimeWindow.morning => 'Morning',
  TimeWindow.afternoon => 'Afternoon',
  TimeWindow.evening => 'Evening',
  TimeWindow.night => 'Night',
};

/// Smoked-glass sheet (AESTHETIC.md section 7.E) with a MAP LAYERS
/// subsection on top (a 2x2 switch for the persisted layer mode, a display
/// preference that
/// Reset leaves alone), then the filter controls: a hardware max dB slider,
/// gel toggle pills for time windows and tags, and a gel Reset button.
class FilterSheet extends ConsumerWidget {
  const FilterSheet({super.key});

  /// Widest the sheet grows on tablets and in landscape.
  static const double maxWidth = 560;

  /// Key of the map layer switch.
  static const Key layerSwitchKey = ValueKey('filter-map-layers');

  /// Key of the divider between the map layers and the filters.
  static const Key layerDividerKey = ValueKey('filter-map-layers-divider');

  static const _layerSegments = <(MapLayerMode, String, IconData?)>[
    (MapLayerMode.both, 'BOTH', Icons.layers),
    (MapLayerMode.heatmap, 'HEATMAP', Icons.blur_on),
    (MapLayerMode.dots, 'DOTS', Icons.scatter_plot),
    (MapLayerMode.off, 'OFF', Icons.layers_clear),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(mapFilterProvider);
    final notifier = ref.read(mapFilterProvider.notifier);
    final layerMode =
        ref.watch(mapLayerModeProvider).value ?? defaultMapLayerMode;
    final text = Theme.of(context).textTheme;
    final limit = filter.maxDb;
    final limitLabel = limit == null ? 'Off' : '${limit.round()} dB';

    final sectionStyle = text.titleSmall?.copyWith(
      color: AsfColors.textMuted,
      shadows: AsfShadows.text,
    );

    Widget sectionLabel(String label) => Text(
      label,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: sectionStyle,
    );

    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxWidth),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: GlassPanel(
              padding: EdgeInsets.zero,
              borderRadius: const BorderRadius.all(Radius.circular(24)),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _GrabHandle(),
                    const SizedBox(height: 10),
                    Text(
                      'FILTERS',
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleLarge?.copyWith(
                        color: AsfColors.textPrimary,
                        letterSpacing: 2,
                        fontWeight: FontWeight.w700,
                        shadows: AsfShadows.text,
                      ),
                    ),
                    const SizedBox(height: 14),
                    sectionLabel('MAP LAYERS'),
                    const SizedBox(height: 8),
                    AeroSegmentedSwitch<MapLayerMode>(
                      key: layerSwitchKey,
                      semanticsLabel: 'Map layers',
                      columns: 2,
                      segments: _layerSegments,
                      value: layerMode,
                      onChanged: (value) => ref
                          .read(mapLayerModeProvider.notifier)
                          .setMode(value),
                    ),
                    const Divider(
                      key: layerDividerKey,
                      height: 28,
                      thickness: 1,
                      color: AsfColors.crimsonHairline,
                    ),
                    Row(
                      children: [
                        Expanded(child: sectionLabel('Max loudness')),
                        const SizedBox(width: 12),
                        LedReadout(
                          key: const Key('filter-max-db-readout'),
                          value: limitLabel,
                          color: limit == null
                              ? AsfColors.phosphorEmerald
                              : AsfColors.crimsonPulse,
                          fontSize: 16,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    AeroSlider(
                      key: const Key('filter-max-db'),
                      min: filterMinDb,
                      max: filterMaxDb,
                      divisions: (filterMaxDb - filterMinDb).round(),
                      value: limit ?? filterMaxDb,
                      label: limitLabel,
                      semanticFormatterCallback: (value) =>
                          value >= filterMaxDb ? 'Off' : '${value.round()} dB',
                      onChanged: (value) => notifier.setMaxDb(
                        value >= filterMaxDb ? null : value,
                      ),
                    ),
                    const SizedBox(height: 8),
                    sectionLabel('Time of day'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final window in TimeWindow.values)
                          AeroToggle(
                            key: Key('filter-window-${window.name}'),
                            label: _windowLabel(window),
                            value: filter.windows.contains(window),
                            onChanged: (_) => notifier.toggleWindow(window),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    sectionLabel('Spot tags'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final tag in SpotTag.presets)
                          AeroToggle(
                            key: Key('filter-tag-${tag.label}'),
                            label: tag.label,
                            value: filter.tags.contains(tag.label),
                            onChanged: (_) => notifier.toggleTag(tag.label),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Align(
                      alignment: Alignment.centerRight,
                      child: GelButton(
                        key: const Key('filter-reset'),
                        onPressed: notifier.reset,
                        child: const Text(
                          'Reset',
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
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

/// Recessed chrome grab bar at the top of the sheet.
class _GrabHandle extends StatelessWidget {
  const _GrabHandle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 40,
        height: 5,
        decoration: BoxDecoration(
          gradient: AsfGradients.recessedChrome,
          borderRadius: const BorderRadius.all(Radius.circular(999)),
          border: Border.all(color: AsfColors.chromeLight, width: 0.5),
        ),
      ),
    );
  }
}
