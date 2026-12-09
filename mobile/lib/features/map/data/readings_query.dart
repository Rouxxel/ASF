import 'dart:async';
import 'dart:math' as math;

import 'package:drift/drift.dart' as drift;
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/database_provider.dart';
import '../../sensing/domain/paired_reading.dart';
import '../domain/heat_cells.dart';
import '../domain/map_filter.dart';
import '../presentation/filter_providers.dart';

/// Inclusive latitude/longitude box used as a query key.
class ReadingBounds {
  const ReadingBounds({
    required this.south,
    required this.north,
    required this.west,
    required this.east,
  });

  /// Bounds of [bounds] grown by one grid step at [zoom] on every side and
  /// snapped outward to that step. Small pans then map to the same key, so the
  /// database query is not re-run on every frame.
  factory ReadingBounds.forViewport(LatLngBounds bounds, double zoom) {
    final step = HeatCells.cellSizeDeg(zoom) * HeatCells.cellsPerTile;
    double down(double v) => (v / step).floor() * step - step;
    double up(double v) => (v / step).ceil() * step + step;
    return ReadingBounds(
      south: math.max(-90, down(bounds.south)),
      north: math.min(90, up(bounds.north)),
      west: math.max(-180, down(bounds.west)),
      east: math.min(180, up(bounds.east)),
    );
  }

  final double south;
  final double north;
  final double west;
  final double east;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReadingBounds &&
          other.south == south &&
          other.north == north &&
          other.west == west &&
          other.east == east;

  @override
  int get hashCode => Object.hash(south, north, west, east);

  @override
  String toString() =>
      'ReadingBounds(south: $south, north: $north, west: $west, east: $east)';
}

/// Loads the readings inside [bounds] once, oldest first.
///
/// This is the single place where map readings are selected: apply a
/// [MapFilter] here so every map layer sees the same data.
///
/// A one-shot query is used instead of a drift watch stream: cancelling a
/// watch stream schedules a timer, which leaks into widget tests whenever the
/// map is disposed. Freshness comes from [readingsChangedProvider].
Future<List<PairedReading>> queryReadings(
  AppDatabase db,
  ReadingBounds bounds, {
  MapFilter? filter,
}) async {
  final t = db.soundReadings;
  // The date range is applied in SQL so fewer rows are loaded. drift stores
  // DateTime as Unix seconds, so the local-midnight bounds compare as instants
  // (UTC); the remaining criteria are checked in Dart on the local time.
  final start = filter?.dateRangeStart?.toUtc();
  final end = filter?.dateRangeEnd?.toUtc();
  final query = db.select(t)
    ..where((r) {
      var where =
          r.latitude.isBetweenValues(bounds.south, bounds.north) &
          r.longitude.isBetweenValues(bounds.west, bounds.east);
      if (start != null) where &= r.recordedAt.isBiggerOrEqualValue(start);
      if (end != null) where &= r.recordedAt.isSmallerThanValue(end);
      return where;
    })
    ..orderBy([
      (r) => drift.OrderingTerm.asc(r.recordedAt),
      (r) => drift.OrderingTerm.asc(r.id),
    ]);
  final rows = await query.get();
  return [
    for (final r in rows)
      if (filter == null || filter.matchesReading(r.dbAvg, r.recordedAt))
        PairedReading(
          lat: r.latitude,
          lon: r.longitude,
          accuracyM: r.accuracyM,
          dbAvg: r.dbAvg,
          dbMin: r.dbMin,
          dbMax: r.dbMax,
          recordedAt: r.recordedAt,
        ),
  ];
}

/// Shortest time between two reloads caused by saved readings. A walk saves
/// a reading every few seconds; this keeps bursts of writes cheap.
///
/// Tests can override it with [Duration.zero] to reload on every write.
final readingsReloadIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 1),
);

/// Counts writes to the readings table, throttled by
/// [readingsReloadIntervalProvider].
///
/// The value is a counter so that every change is a new value: Riverpod only
/// notifies dependents when the value changes, so a `void` signal would only
/// trigger the first reload.
final readingsChangedProvider =
    NotifierProvider.autoDispose<ReadingsChangedNotifier, int>(
      ReadingsChangedNotifier.new,
    );

/// See [readingsChangedProvider].
///
/// The first write after a quiet period bumps the counter at once. Writes
/// during the following interval are collapsed into one trailing bump when the
/// interval ends, so the last write is never lost.
class ReadingsChangedNotifier extends Notifier<int> {
  Timer? _timer;
  bool _pending = false;
  Duration _interval = Duration.zero;

  @override
  int build() {
    final db = ref.watch(databaseProvider);
    _interval = ref.watch(readingsReloadIntervalProvider);
    final sub = db
        .tableUpdates(drift.TableUpdateQuery.onTable(db.soundReadings))
        .listen((_) => _onWrite());
    ref.onDispose(() {
      sub.cancel();
      _timer?.cancel();
      _timer = null;
      _pending = false;
    });
    return 0;
  }

  void _onWrite() {
    if (_interval <= Duration.zero) {
      state++;
    } else if (_timer != null) {
      _pending = true;
    } else {
      state++;
      _timer = Timer(_interval, _onIntervalEnd);
    }
  }

  void _onIntervalEnd() {
    _timer = null;
    if (_pending) {
      _pending = false;
      state++;
      _timer = Timer(_interval, _onIntervalEnd);
    }
  }
}

/// Readings for the given bounds (see [queryReadings]); reloads when a reading
/// is saved.
final readingsInBoundsProvider = FutureProvider.autoDispose
    .family<List<PairedReading>, ReadingBounds>((ref, bounds) {
      ref.watch(readingsChangedProvider);
      return queryReadings(
        ref.watch(databaseProvider),
        bounds,
        filter: ref.watch(mapFilterProvider),
      );
    }, retry: (_, _) => null);
