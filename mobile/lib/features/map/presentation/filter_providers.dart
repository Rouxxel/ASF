import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/map_filter.dart';

/// Holds the filter applied to the map's heatmap and spot markers.
class MapFilterNotifier extends Notifier<MapFilter> {
  @override
  MapFilter build() => MapFilter();

  /// Sets the maximum dB, or removes the limit when [maxDb] is null.
  void setMaxDb(double? maxDb) {
    state = maxDb == null
        ? state.copyWith(clearMaxDb: true)
        : state.copyWith(maxDb: maxDb);
  }

  /// Adds [window] to the allowed windows, or removes it if already present.
  void toggleWindow(TimeWindow window) {
    final next = {...state.windows};
    if (!next.remove(window)) next.add(window);
    state = state.copyWith(windows: next);
  }

  /// Adds [tag] to the allowed tags, or removes it if already present.
  void toggleTag(String tag) {
    final next = {...state.tags};
    if (!next.remove(tag)) next.add(tag);
    state = state.copyWith(tags: next);
  }

  /// Clears every restriction.
  void reset() => state = MapFilter();
}

final mapFilterProvider = NotifierProvider<MapFilterNotifier, MapFilter>(
  MapFilterNotifier.new,
);
