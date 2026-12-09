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
  /// Selecting a window clears the time range.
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

  /// Sets the allowed local clock times and clears the time windows.
  void setTimeRange(TimeOfDayRange range) {
    state = state.copyWith(timeRange: range, windows: const {});
  }

  /// Removes the time range restriction.
  void clearTimeRange() => state = state.copyWith(clearTimeRange: true);

  /// Sets the inclusive local date range; a null end leaves that side open.
  void setDateRange(DateTime? from, DateTime? to) {
    state = state.copyWith(
      fromDate: from,
      clearFromDate: from == null,
      toDate: to,
      clearToDate: to == null,
    );
  }

  /// Adds [month] (1 to 12) to the allowed months, or removes it if already
  /// present.
  void toggleMonth(int month) {
    RangeError.checkValueInInterval(month, 1, 12, 'month');
    final next = {...state.months};
    if (!next.remove(month)) next.add(month);
    state = state.copyWith(months: next);
  }

  /// Sets the allowed kind of day, or allows every day when [kind] is null.
  void setDayKind(DayKind? kind) {
    state = kind == null
        ? state.copyWith(clearDayKind: true)
        : state.copyWith(dayKind: kind);
  }

  /// Clears every restriction. The map layer mode is a separate setting and
  /// is not affected.
  void reset() => state = MapFilter();
}

final mapFilterProvider = NotifierProvider<MapFilterNotifier, MapFilter>(
  MapFilterNotifier.new,
);
