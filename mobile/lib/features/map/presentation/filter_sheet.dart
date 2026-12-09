import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/aero_hardware_key.dart';
import '../../../core/theme/widgets/aero_lcd_display.dart';
import '../../../core/theme/widgets/aero_segmented_switch.dart';
import '../../../core/theme/widgets/aero_slider.dart';
import '../../../core/theme/widgets/aero_toggle.dart';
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

/// Opens the filter sheet as a modal bottom sheet. The sheet stays below the
/// top safe-area inset and is capped at [FilterSheet.maxHeightFactor] of the
/// space below it.
Future<void> showFilterSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: AsfColors.black.withValues(alpha: 0),
    builder: (_) => const FilterSheet(),
  );
}

/// Asks the user for a clock time, starting at [initial]. Resolves to null
/// when cancelled.
typedef FilterTimePicker = Future<TimeOfDay?> Function(
  BuildContext context,
  TimeOfDay initial,
);

/// Asks the user for a date range between [firstDate] and [lastDate],
/// starting at [initial] (may be null). Resolves to null when cancelled.
typedef FilterDateRangePicker = Future<DateTimeRange?> Function(
  BuildContext context, {
  DateTimeRange? initial,
  required DateTime firstDate,
  required DateTime lastDate,
  required DateTime currentDate,
});

/// Time picker used by the TIME OF DAY FROM and TO keys. Tests override it
/// to return fixed values.
final filterTimePickerProvider = Provider<FilterTimePicker>(
  (ref) => showFilterTimePicker,
);

/// Date range picker used by the Custom date preset. Tests override it to
/// return fixed values.
final filterDateRangePickerProvider = Provider<FilterDateRangePicker>(
  (ref) => showFilterDateRangePicker,
);

/// Clock for the date presets (Last 7 days, This month, This year).
final filterClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Opens the Material 24 h time picker in the app's picker theme.
Future<TimeOfDay?> showFilterTimePicker(
  BuildContext context,
  TimeOfDay initial,
) {
  return showTimePicker(
    context: context,
    initialTime: initial,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
      child: FilterPickerTheme(child: child!),
    ),
  );
}

/// Opens the Material date range picker in the app's picker theme.
Future<DateTimeRange?> showFilterDateRangePicker(
  BuildContext context, {
  DateTimeRange? initial,
  required DateTime firstDate,
  required DateTime lastDate,
  required DateTime currentDate,
}) {
  return showDateRangePicker(
    context: context,
    firstDate: firstDate,
    lastDate: lastDate,
    currentDate: currentDate,
    initialDateRange: initial,
    builder: (context, child) => FilterPickerTheme(child: child!),
  );
}

/// Dark, crimson-accented theme for the Material time and date pickers.
class FilterPickerTheme extends StatelessWidget {
  const FilterPickerTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final clear = AsfColors.black.withValues(alpha: 0);
    return Theme(
      data: base.copyWith(
        colorScheme: base.colorScheme.copyWith(
          primary: AsfColors.crimsonPulse,
          onPrimary: AsfColors.textPrimary,
          primaryContainer: AsfColors.bloodLacquer,
          onPrimaryContainer: AsfColors.textPrimary,
          secondaryContainer: AsfColors.crimsonOverlay,
          onSecondaryContainer: AsfColors.textPrimary,
          surface: AsfColors.obsidianVoid,
          onSurface: AsfColors.textPrimary,
          onSurfaceVariant: AsfColors.textMuted,
          surfaceContainerHigh: AsfColors.chromeDark,
          surfaceContainerHighest: AsfColors.smokedChrome,
          outline: AsfColors.chromeLight,
          outlineVariant: AsfColors.crimsonHairline,
        ),
        datePickerTheme: DatePickerThemeData(
          backgroundColor: AsfColors.chromeDark,
          surfaceTintColor: clear,
          headerBackgroundColor: AsfColors.bloodLacquer,
          headerForegroundColor: AsfColors.textPrimary,
          dividerColor: AsfColors.crimsonHairline,
          rangePickerBackgroundColor: AsfColors.obsidianVoid,
          rangePickerSurfaceTintColor: clear,
          rangePickerHeaderBackgroundColor: AsfColors.bloodLacquer,
          rangePickerHeaderForegroundColor: AsfColors.textPrimary,
          rangeSelectionBackgroundColor: AsfColors.crimsonOverlay,
          todayBorder: const BorderSide(color: AsfColors.crimsonPulse),
        ),
        timePickerTheme: const TimePickerThemeData(
          backgroundColor: AsfColors.chromeDark,
          dialBackgroundColor: AsfColors.obsidianVoid,
          dialHandColor: AsfColors.crimsonPulse,
          hourMinuteColor: AsfColors.smokedChrome,
          hourMinuteTextColor: AsfColors.textPrimary,
          entryModeIconColor: AsfColors.textMuted,
        ),
      ),
      child: child,
    );
  }
}

String _windowLabel(TimeWindow window) => switch (window) {
  TimeWindow.morning => 'Morning',
  TimeWindow.afternoon => 'Afternoon',
  TimeWindow.evening => 'Evening',
  TimeWindow.night => 'Night',
};

/// Date presets of the DATE section.
enum FilterDatePreset {
  /// No date restriction.
  allTime,

  /// Today and the six days before it.
  last7Days,

  /// The current calendar month, first to last day.
  thisMonth,

  /// The current calendar year, 1 Jan to 31 Dec.
  thisYear,

  /// A range chosen in the date range picker.
  custom;

  /// Label of the preset pill.
  String get label => switch (this) {
    allTime => 'All time',
    last7Days => 'Last 7 days',
    thisMonth => 'This month',
    thisYear => 'This year',
    custom => 'Custom',
  };

  /// Inclusive local day range of a fixed preset relative to [now], or null
  /// for [allTime] and [custom].
  DateTimeRange? rangeFor(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return switch (this) {
      allTime || custom => null,
      last7Days => DateTimeRange(
        start: DateTime(today.year, today.month, today.day - 6),
        end: today,
      ),
      thisMonth => DateTimeRange(
        start: DateTime(today.year, today.month),
        end: DateTime(today.year, today.month + 1, 0),
      ),
      thisYear => DateTimeRange(
        start: DateTime(today.year),
        end: DateTime(today.year, 12, 31),
      ),
    };
  }

  /// The preset matching [filter]'s date range relative to [now].
  static FilterDatePreset of(MapFilter filter, DateTime now) {
    final from = filter.fromDate;
    final to = filter.toDate;
    if (from == null && to == null) return allTime;
    for (final preset in const [last7Days, thisMonth, thisYear]) {
      final range = preset.rangeFor(now)!;
      if (range.start == from && range.end == to) return preset;
    }
    return custom;
  }
}

const _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _two(int value) => value.toString().padLeft(2, '0');

/// `HH:MM` for [minutes] since midnight, or `--:--` when null.
String formatFilterMinutes(int? minutes) =>
    minutes == null ? '--:--' : '${_two(minutes ~/ 60)}:${_two(minutes % 60)}';

/// `DD Mon YYYY` for [day], or `--` when null.
String formatFilterDay(DateTime? day) => day == null
    ? '--'
    : '${_two(day.day)} ${_monthNames[day.month - 1]} ${day.year}';

/// Smoked-glass sheet (AESTHETIC.md section 7.E) with a MAP LAYERS
/// subsection on top (a 2x2 switch for the persisted layer mode, a display
/// preference that Reset leaves alone), then the filter controls in groups
/// split by crimson hairlines: a hardware MAX LOUDNESS slider; TIME OF DAY
/// (part-of-day pills or a custom FROM/TO range), DATE (presets), MONTHS and
/// DAYS; SPOT TAGS pills. A full-width RESET hardware key closes the sheet.
class FilterSheet extends ConsumerStatefulWidget {
  const FilterSheet({super.key});

  /// Widest the sheet grows on tablets and in landscape.
  static const double maxWidth = 560;

  /// Tallest the sheet grows, as a share of the height it is given (the
  /// space below the top safe-area inset when opened by [showFilterSheet]).
  static const double maxHeightFactor = 0.88;

  /// Key of the map layer switch.
  static const Key layerSwitchKey = ValueKey('filter-map-layers');

  /// Key of the divider between the map layers and the filters.
  static const Key layerDividerKey = ValueKey('filter-map-layers-divider');

  /// Key of the divider between MAX LOUDNESS and the time and date filters.
  static const Key loudnessDividerKey = ValueKey('filter-loudness-divider');

  /// Key of the divider between the time and date filters and SPOT TAGS.
  static const Key dateDividerKey = ValueKey('filter-date-divider');

  /// Key of the full-width RESET key.
  static const Key resetKey = ValueKey('filter-reset');

  /// Key of the "Custom range" toggle of TIME OF DAY.
  static const Key customTimeKey = ValueKey('filter-time-custom');

  /// Key of the FROM time key.
  static const Key timeFromKey = ValueKey('filter-time-from');

  /// Key of the TO time key.
  static const Key timeToKey = ValueKey('filter-time-to');

  /// Key of the LCD showing the custom time range.
  static const Key timeLcdKey = ValueKey('filter-time-lcd');

  /// Key of the LCD showing the date range.
  static const Key dateLcdKey = ValueKey('filter-date-lcd');

  /// Key of the DAYS switch (All, Weekdays, Weekends).
  static const Key dayKindSwitchKey = ValueKey('filter-days');

  /// Key of the pill for a date [preset].
  static Key datePresetKey(FilterDatePreset preset) =>
      ValueKey('filter-date-${preset.name}');

  /// Key of the pill for [month] (1 to 12).
  static Key monthKey(int month) => ValueKey('filter-month-$month');

  static const _layerSegments = <(MapLayerMode, String, IconData?)>[
    (MapLayerMode.both, 'BOTH', Icons.layers),
    (MapLayerMode.heatmap, 'HEATMAP', Icons.blur_on),
    (MapLayerMode.dots, 'DOTS', Icons.scatter_plot),
    (MapLayerMode.off, 'OFF', Icons.layers_clear),
  ];

  static const _daySegments = <(DayKind?, String, IconData?)>[
    (null, 'ALL', null),
    (DayKind.weekdays, 'WEEKDAYS', null),
    (DayKind.weekends, 'WEEKENDS', null),
  ];

  @override
  ConsumerState<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<FilterSheet> {
  /// Custom range switched on before both ends were picked.
  bool _customTime = false;

  /// Ends picked while no range is set yet, in minutes since midnight.
  int? _pendingStart;
  int? _pendingEnd;

  MapFilterNotifier get _notifier => ref.read(mapFilterProvider.notifier);

  void _clearCustomTime() {
    _customTime = false;
    _pendingStart = null;
    _pendingEnd = null;
  }

  void _toggleWindow(TimeWindow window) {
    setState(_clearCustomTime);
    _notifier.toggleWindow(window);
  }

  void _setCustomTime(bool on) {
    final filter = ref.read(mapFilterProvider);
    if (on) {
      setState(() => _customTime = true);
      for (final window in filter.windows) {
        _notifier.toggleWindow(window);
      }
    } else {
      setState(_clearCustomTime);
      _notifier.clearTimeRange();
    }
  }

  Future<void> _pickTime({required bool start}) async {
    final range = ref.read(mapFilterProvider).timeRange;
    final current = start
        ? (range?.startMinutes ?? _pendingStart)
        : (range?.endMinutes ?? _pendingEnd);
    final minutes = current ?? 0;
    final picked = await ref.read(filterTimePickerProvider)(
      context,
      TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    if (picked == null || !mounted) return;
    final value = picked.hour * 60 + picked.minute;
    final latest = ref.read(mapFilterProvider).timeRange;
    final from = start ? value : (latest?.startMinutes ?? _pendingStart);
    final to = start ? (latest?.endMinutes ?? _pendingEnd) : value;
    setState(() {
      _customTime = true;
      _pendingStart = from;
      _pendingEnd = to;
    });
    if (from != null && to != null) {
      _notifier.setTimeRange(
        TimeOfDayRange(startMinutes: from, endMinutes: to),
      );
    }
  }

  Future<void> _selectDatePreset(FilterDatePreset preset) async {
    final now = ref.read(filterClockProvider)();
    if (preset == FilterDatePreset.allTime) {
      _notifier.setDateRange(null, null);
      return;
    }
    if (preset != FilterDatePreset.custom) {
      final range = preset.rangeFor(now)!;
      _notifier.setDateRange(range.start, range.end);
      return;
    }
    final firstDate = DateTime(2000);
    final lastDate = DateTime(now.year + 1, 12, 31);
    final filter = ref.read(mapFilterProvider);
    final from = filter.fromDate;
    final to = filter.toDate;
    final initial =
        from != null &&
            to != null &&
            !from.isBefore(firstDate) &&
            !to.isAfter(lastDate)
        ? DateTimeRange(start: from, end: to)
        : null;
    final picked = await ref.read(filterDateRangePickerProvider)(
      context,
      initial: initial,
      firstDate: firstDate,
      lastDate: lastDate,
      currentDate: now,
    );
    if (picked == null || !mounted) return;
    _notifier.setDateRange(picked.start, picked.end);
  }

  void _reset() {
    setState(_clearCustomTime);
    _notifier.reset();
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(mapFilterProvider);
    final notifier = _notifier;
    final layerMode =
        ref.watch(mapLayerModeProvider).value ?? defaultMapLayerMode;
    final now = ref.watch(filterClockProvider)();
    final text = Theme.of(context).textTheme;
    final limit = filter.maxDb;
    final limitLabel = limit == null ? 'Off' : '${limit.round()} dB';

    final range = filter.timeRange;
    final customOn = range != null || _customTime;
    final startMinutes = range?.startMinutes ?? _pendingStart;
    final endMinutes = range?.endMinutes ?? _pendingEnd;
    final preset = FilterDatePreset.of(filter, now);
    final dateLabel = filter.fromDate == null && filter.toDate == null
        ? 'ALL TIME'
        : '${formatFilterDay(filter.fromDate)} - '
              '${formatFilterDay(filter.toDate)}';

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

    Widget sectionDivider(Key key) => Divider(
      key: key,
      height: 28,
      thickness: 1,
      color: AsfColors.crimsonHairline,
    );

    final title = Text(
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
    );

    // The grab bar and the title stay pinned; everything below them scrolls
    // inside the panel once the sheet reaches its height cap.
    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: FilterSheet.maxWidth,
            maxHeight: constraints.hasBoundedHeight
                ? constraints.maxHeight * FilterSheet.maxHeightFactor
                : double.infinity,
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: GlassPanel(
                padding: EdgeInsets.zero,
                borderRadius: const BorderRadius.all(Radius.circular(24)),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _GrabHandle(),
                          const SizedBox(height: 10),
                          title,
                        ],
                      ),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            sectionLabel('MAP LAYERS'),
                            const SizedBox(height: 8),
                            AeroSegmentedSwitch<MapLayerMode>(
                              key: FilterSheet.layerSwitchKey,
                              semanticsLabel: 'Map layers',
                              columns: 2,
                              segments: FilterSheet._layerSegments,
                              value: layerMode,
                              onChanged: (value) => ref
                                  .read(mapLayerModeProvider.notifier)
                                  .setMode(value),
                            ),
                            sectionDivider(FilterSheet.layerDividerKey),
                            Row(
                              children: [
                                Expanded(child: sectionLabel('MAX LOUDNESS')),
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
                                  value >= filterMaxDb
                                  ? 'Off'
                                  : '${value.round()} dB',
                              onChanged: (value) => notifier.setMaxDb(
                                value >= filterMaxDb ? null : value,
                              ),
                            ),
                            sectionDivider(FilterSheet.loudnessDividerKey),
                            sectionLabel('TIME OF DAY'),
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
                                    onChanged: (_) => _toggleWindow(window),
                                  ),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: AeroToggle(
                                    key: FilterSheet.customTimeKey,
                                    label: 'Custom range',
                                    icon: Icons.schedule,
                                    value: customOn,
                                    onChanged: _setCustomTime,
                                  ),
                                ),
                              ],
                            ),
                            if (customOn) ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  AeroHardwareKey(
                                    key: FilterSheet.timeFromKey,
                                    icon: Icons.schedule,
                                    label: 'FROM',
                                    active: startMinutes != null,
                                    onPressed: () => _pickTime(start: true),
                                  ),
                                  const SizedBox(width: 8),
                                  AeroHardwareKey(
                                    key: FilterSheet.timeToKey,
                                    icon: Icons.update,
                                    label: 'TO',
                                    active: endMinutes != null,
                                    onPressed: () => _pickTime(start: false),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: AeroLcdDisplay(
                                      key: FilterSheet.timeLcdKey,
                                      label: 'RANGE',
                                      value:
                                          '${formatFilterMinutes(startMinutes)} - '
                                          '${formatFilterMinutes(endMinutes)}',
                                      glowColor: range == null
                                          ? AsfColors.amberPeak
                                          : AsfColors.phosphorEmerald,
                                      valueFontSize: 18,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 16),
                            sectionLabel('DATE'),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final p in FilterDatePreset.values)
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: AeroToggle(
                                      key: FilterSheet.datePresetKey(p),
                                      label: p.label,
                                      icon: p == FilterDatePreset.custom
                                          ? Icons.date_range
                                          : null,
                                      value: p == preset,
                                      onChanged: (_) => _selectDatePreset(p),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            AeroLcdDisplay(
                              key: FilterSheet.dateLcdKey,
                              label: 'DATES',
                              value: dateLabel,
                              valueFontSize: 18,
                            ),
                            const SizedBox(height: 12),
                            sectionLabel('MONTHS'),
                            const SizedBox(height: 8),
                            _MonthGrid(
                              selected: filter.months,
                              onToggle: notifier.toggleMonth,
                            ),
                            const SizedBox(height: 12),
                            sectionLabel('DAYS'),
                            const SizedBox(height: 8),
                            AeroSegmentedSwitch<DayKind?>(
                              key: FilterSheet.dayKindSwitchKey,
                              semanticsLabel: 'Days',
                              segments: FilterSheet._daySegments,
                              value: filter.dayKind,
                              onChanged: notifier.setDayKind,
                            ),
                            sectionDivider(FilterSheet.dateDividerKey),
                            sectionLabel('SPOT TAGS'),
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
                                    onChanged: (_) =>
                                        notifier.toggleTag(tag.label),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            SizedBox(
                              width: double.infinity,
                              child: AeroHardwareKey(
                                key: FilterSheet.resetKey,
                                icon: Icons.restart_alt,
                                label: 'RESET',
                                onPressed: _reset,
                              ),
                            ),
                          ],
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

/// Twelve month pills, Jan to Dec, three per row.
class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.selected, required this.onToggle});

  final Set<int> selected;
  final ValueChanged<int> onToggle;

  static const int _perRow = 3;
  static const double _gap = 8;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cellWidth =
            (constraints.maxWidth - _gap * (_perRow - 1)) / _perRow;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var row = 0; row < 12 ~/ _perRow; row++) ...[
              if (row > 0) const SizedBox(height: _gap),
              Row(
                children: [
                  for (var col = 0; col < _perRow; col++) ...[
                    if (col > 0) const SizedBox(width: _gap),
                    SizedBox(
                      width: cellWidth,
                      child: _month(row * _perRow + col + 1, cellWidth),
                    ),
                  ],
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  /// Pill filling its cell; scales down as a whole when the label needs more
  /// room than the cell has.
  Widget _month(int month, double cellWidth) => FittedBox(
    fit: BoxFit.scaleDown,
    child: ConstrainedBox(
      constraints: BoxConstraints(minWidth: cellWidth),
      child: AeroToggle(
        key: FilterSheet.monthKey(month),
        label: _monthNames[month - 1],
        value: selected.contains(month),
        onChanged: (_) => onToggle(month),
      ),
    ),
  );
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
