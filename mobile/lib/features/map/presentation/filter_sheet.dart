import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/gel_button.dart';
import '../../../core/theme/widgets/glass_panel.dart';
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

/// Filter controls: max dB slider, time window chips, tag chips and Reset.
class FilterSheet extends ConsumerWidget {
  const FilterSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(mapFilterProvider);
    final notifier = ref.read(mapFilterProvider.notifier);
    final text = Theme.of(context).textTheme;
    final limit = filter.maxDb;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: GlassPanel(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Filters', style: text.titleLarge),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Max loudness', style: text.titleSmall),
                    Text(
                      limit == null ? 'Off' : '${limit.round()} dB',
                      style: text.labelMedium,
                    ),
                  ],
                ),
                Slider(
                  key: const Key('filter-max-db'),
                  min: filterMinDb,
                  max: filterMaxDb,
                  divisions: (filterMaxDb - filterMinDb).round(),
                  value: limit ?? filterMaxDb,
                  onChanged: (value) =>
                      notifier.setMaxDb(value >= filterMaxDb ? null : value),
                ),
                const SizedBox(height: 8),
                Text('Time of day', style: text.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final window in TimeWindow.values)
                      FilterChip(
                        key: Key('filter-window-${window.name}'),
                        label: Text(_windowLabel(window)),
                        selected: filter.windows.contains(window),
                        onSelected: (_) => notifier.toggleWindow(window),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text('Spot tags', style: text.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final tag in SpotTag.presets)
                      FilterChip(
                        key: Key('filter-tag-${tag.label}'),
                        label: Text(tag.label),
                        selected: filter.tags.contains(tag.label),
                        onSelected: (_) => notifier.toggleTag(tag.label),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                Align(
                  alignment: Alignment.centerRight,
                  child: GelButton(
                    key: const Key('filter-reset'),
                    onPressed: notifier.reset,
                    child: const Text('Reset'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
