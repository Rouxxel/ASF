/// Part of the day, evaluated on the local time of a timestamp.
enum TimeWindow {
  /// 05:00-11:59.
  morning,

  /// 12:00-16:59.
  afternoon,

  /// 17:00-20:59.
  evening,

  /// 21:00-04:59.
  night;

  /// Returns the window containing [timestamp], using its local time.
  static TimeWindow of(DateTime timestamp) {
    final hour = timestamp.toLocal().hour;
    if (hour >= 5 && hour < 12) return TimeWindow.morning;
    if (hour >= 12 && hour < 17) return TimeWindow.afternoon;
    if (hour >= 17 && hour < 21) return TimeWindow.evening;
    return TimeWindow.night;
  }
}

/// Kind of calendar day, evaluated on the local date of a timestamp.
enum DayKind {
  /// Monday to Friday.
  weekdays,

  /// Saturday and Sunday.
  weekends;

  /// Whether [timestamp] falls on this kind of day, using its local date.
  bool contains(DateTime timestamp) {
    final weekday = timestamp.toLocal().weekday;
    final weekend = weekday == DateTime.saturday || weekday == DateTime.sunday;
    return this == DayKind.weekends ? weekend : !weekend;
  }
}

/// Range of local clock times, in minutes since local midnight.
///
/// The start is inclusive and the end exclusive. The range may cross
/// midnight (22:00 to 03:00 is `start > end`). When start equals end the
/// range covers the whole day.
class TimeOfDayRange {
  /// Creates a range from [startMinutes] to [endMinutes], each 0 to 1439.
  TimeOfDayRange({required this.startMinutes, required this.endMinutes}) {
    RangeError.checkValueInInterval(
      startMinutes,
      0,
      minutesPerDay - 1,
      'startMinutes',
    );
    RangeError.checkValueInInterval(
      endMinutes,
      0,
      minutesPerDay - 1,
      'endMinutes',
    );
  }

  /// Number of minutes in a day.
  static const int minutesPerDay = 24 * 60;

  /// Start, in minutes since local midnight (inclusive).
  final int startMinutes;

  /// End, in minutes since local midnight (exclusive).
  final int endMinutes;

  /// True when the range covers the whole day (start equals end).
  bool get isAllDay => startMinutes == endMinutes;

  /// True when the range wraps past midnight.
  bool get crossesMidnight => startMinutes > endMinutes;

  /// Whether the local clock time of [timestamp] is inside the range.
  bool contains(DateTime timestamp) {
    final local = timestamp.toLocal();
    final minute = local.hour * 60 + local.minute;
    if (isAllDay) return true;
    if (crossesMidnight) return minute >= startMinutes || minute < endMinutes;
    return minute >= startMinutes && minute < endMinutes;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TimeOfDayRange &&
          other.startMinutes == startMinutes &&
          other.endMinutes == endMinutes;

  @override
  int get hashCode => Object.hash(startMinutes, endMinutes);

  @override
  String toString() => 'TimeOfDayRange($startMinutes, $endMinutes)';
}

/// Immutable map filter. An empty or null field means no restriction.
///
/// All time criteria are evaluated on the local time of a timestamp.
class MapFilter {
  /// Creates a filter; the sets are copied and made unmodifiable.
  ///
  /// [windows] and [timeRange] are mutually exclusive: passing both throws an
  /// [ArgumentError]. [fromDate] and [toDate] are reduced to their local
  /// calendar day and swapped when given in reverse order. [months] must be
  /// 1 to 12.
  MapFilter({
    this.maxDb,
    Set<TimeWindow> windows = const {},
    Set<String> tags = const {},
    this.timeRange,
    DateTime? fromDate,
    DateTime? toDate,
    Set<int> months = const {},
    this.dayKind,
  }) : windows = Set.unmodifiable(windows),
       tags = Set.unmodifiable(tags),
       months = Set.unmodifiable(months),
       fromDate = _earlier(_day(fromDate), _day(toDate)),
       toDate = _later(_day(fromDate), _day(toDate)) {
    if (timeRange != null && windows.isNotEmpty) {
      throw ArgumentError('windows and timeRange are mutually exclusive');
    }
    for (final month in months) {
      RangeError.checkValueInInterval(month, 1, 12, 'months');
    }
  }

  /// Maximum average dB (inclusive), or null for no limit.
  final double? maxDb;

  /// Allowed time windows; empty allows all. Exclusive with [timeRange].
  final Set<TimeWindow> windows;

  /// Allowed spot tags; empty allows all. Ignored for readings.
  final Set<String> tags;

  /// Allowed local clock times, or null for all. Exclusive with [windows].
  final TimeOfDayRange? timeRange;

  /// First allowed local calendar day (inclusive, local midnight), or null
  /// for no lower bound.
  final DateTime? fromDate;

  /// Last allowed local calendar day (inclusive, local midnight), or null for
  /// no upper bound.
  final DateTime? toDate;

  /// Allowed months (1 to 12) of any year; empty allows all.
  final Set<int> months;

  /// Allowed kind of day, or null for all.
  final DayKind? dayKind;

  /// Earliest allowed instant: local midnight starting [fromDate].
  DateTime? get dateRangeStart => fromDate;

  /// First instant after the allowed range: local midnight after [toDate]
  /// (exclusive bound).
  DateTime? get dateRangeEnd {
    final to = toDate;
    return to == null ? null : DateTime(to.year, to.month, to.day + 1);
  }

  /// True when the filter restricts nothing.
  bool get isEmpty =>
      maxDb == null &&
      windows.isEmpty &&
      tags.isEmpty &&
      timeRange == null &&
      fromDate == null &&
      toDate == null &&
      months.isEmpty &&
      dayKind == null;

  /// True when at least one restriction is set.
  bool get isActive => !isEmpty;

  /// Returns a copy with the given fields replaced. Pass a `clear...` flag to
  /// reset that field to null.
  ///
  /// Passing a non-null [timeRange] clears [windows] and passing non-empty
  /// [windows] clears [timeRange], unless both are passed (which throws).
  MapFilter copyWith({
    double? maxDb,
    bool clearMaxDb = false,
    Set<TimeWindow>? windows,
    Set<String>? tags,
    TimeOfDayRange? timeRange,
    bool clearTimeRange = false,
    DateTime? fromDate,
    bool clearFromDate = false,
    DateTime? toDate,
    bool clearToDate = false,
    Set<int>? months,
    DayKind? dayKind,
    bool clearDayKind = false,
  }) {
    final setsWindows = windows != null && windows.isNotEmpty;
    return MapFilter(
      maxDb: clearMaxDb ? null : (maxDb ?? this.maxDb),
      windows: windows ?? (timeRange != null ? const {} : this.windows),
      tags: tags ?? this.tags,
      timeRange: clearTimeRange
          ? null
          : (timeRange ?? (setsWindows ? null : this.timeRange)),
      fromDate: clearFromDate ? null : (fromDate ?? this.fromDate),
      toDate: clearToDate ? null : (toDate ?? this.toDate),
      months: months ?? this.months,
      dayKind: clearDayKind ? null : (dayKind ?? this.dayKind),
    );
  }

  /// Whether a reading matches. Readings have no tag, so tags are ignored.
  bool matchesReading(double dbAvg, DateTime timestamp) {
    final limit = maxDb;
    if (limit != null && dbAvg > limit) return false;
    if (windows.isNotEmpty && !windows.contains(TimeWindow.of(timestamp))) {
      return false;
    }
    final range = timeRange;
    if (range != null && !range.contains(timestamp)) return false;
    final start = dateRangeStart;
    if (start != null && timestamp.isBefore(start)) return false;
    final end = dateRangeEnd;
    if (end != null && !timestamp.isBefore(end)) return false;
    if (months.isNotEmpty && !months.contains(timestamp.toLocal().month)) {
      return false;
    }
    final kind = dayKind;
    if (kind != null && !kind.contains(timestamp)) return false;
    return true;
  }

  /// Whether a spot matches. When [tags] is set, a spot with a null tag does
  /// not match.
  bool matches(double dbAvg, DateTime timestamp, String? tag) {
    if (!matchesReading(dbAvg, timestamp)) return false;
    if (tags.isNotEmpty && !tags.contains(tag)) return false;
    return true;
  }

  static DateTime? _day(DateTime? value) {
    if (value == null) return null;
    final local = value.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  static DateTime? _earlier(DateTime? a, DateTime? b) =>
      a != null && b != null && b.isBefore(a) ? b : a;

  static DateTime? _later(DateTime? a, DateTime? b) =>
      a != null && b != null && b.isBefore(a) ? a : b;

  static bool _sameSet<T>(Set<T> a, Set<T> b) =>
      a.length == b.length && a.containsAll(b);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MapFilter &&
          other.maxDb == maxDb &&
          _sameSet(other.windows, windows) &&
          _sameSet(other.tags, tags) &&
          other.timeRange == timeRange &&
          other.fromDate == fromDate &&
          other.toDate == toDate &&
          _sameSet(other.months, months) &&
          other.dayKind == dayKind;

  @override
  int get hashCode => Object.hash(
    maxDb,
    Object.hashAllUnordered(windows),
    Object.hashAllUnordered(tags),
    timeRange,
    fromDate,
    toDate,
    Object.hashAllUnordered(months),
    dayKind,
  );

  @override
  String toString() =>
      'MapFilter(maxDb: $maxDb, windows: $windows, tags: $tags, '
      'timeRange: $timeRange, fromDate: $fromDate, toDate: $toDate, '
      'months: $months, dayKind: $dayKind)';
}
