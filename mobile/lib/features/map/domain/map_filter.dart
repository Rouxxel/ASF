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

/// Immutable map filter. An empty or null field means no restriction.
class MapFilter {
  /// Creates a filter; [windows] and [tags] are copied and made unmodifiable.
  MapFilter({
    this.maxDb,
    Set<TimeWindow> windows = const {},
    Set<String> tags = const {},
  }) : windows = Set.unmodifiable(windows),
       tags = Set.unmodifiable(tags);

  /// Maximum average dB (inclusive), or null for no limit.
  final double? maxDb;

  /// Allowed time windows; empty allows all.
  final Set<TimeWindow> windows;

  /// Allowed spot tags; empty allows all. Ignored for readings.
  final Set<String> tags;

  /// True when the filter restricts nothing.
  bool get isEmpty => maxDb == null && windows.isEmpty && tags.isEmpty;

  /// True when at least one restriction is set.
  bool get isActive => !isEmpty;

  /// Returns a copy with the given fields replaced. Pass [clearMaxDb] to
  /// reset [maxDb] to null.
  MapFilter copyWith({
    double? maxDb,
    bool clearMaxDb = false,
    Set<TimeWindow>? windows,
    Set<String>? tags,
  }) {
    return MapFilter(
      maxDb: clearMaxDb ? null : (maxDb ?? this.maxDb),
      windows: windows ?? this.windows,
      tags: tags ?? this.tags,
    );
  }

  /// Whether a reading matches. Readings have no tag, so tags are ignored.
  bool matchesReading(double dbAvg, DateTime timestamp) {
    final limit = maxDb;
    if (limit != null && dbAvg > limit) return false;
    if (windows.isNotEmpty && !windows.contains(TimeWindow.of(timestamp))) {
      return false;
    }
    return true;
  }

  /// Whether a spot matches. When [tags] is set, a spot with a null tag does
  /// not match.
  bool matches(double dbAvg, DateTime timestamp, String? tag) {
    if (!matchesReading(dbAvg, timestamp)) return false;
    if (tags.isNotEmpty && !tags.contains(tag)) return false;
    return true;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MapFilter &&
          other.maxDb == maxDb &&
          other.windows.length == windows.length &&
          other.windows.containsAll(windows) &&
          other.tags.length == tags.length &&
          other.tags.containsAll(tags);

  @override
  int get hashCode => Object.hash(
    maxDb,
    Object.hashAllUnordered(windows),
    Object.hashAllUnordered(tags),
  );

  @override
  String toString() =>
      'MapFilter(maxDb: $maxDb, windows: $windows, tags: $tags)';
}
