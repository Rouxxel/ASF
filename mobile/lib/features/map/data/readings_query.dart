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
  final query = db.select(t)
    ..where(
      (r) =>
          r.latitude.isBetweenValues(bounds.south, bounds.north) &
          r.longitude.isBetweenValues(bounds.west, bounds.east),
    )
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

/// Emits whenever rows of the readings table are written.
final readingsChangedProvider = StreamProvider.autoDispose<void>((ref) {
  final db = ref.watch(databaseProvider);
  return db
      .tableUpdates(drift.TableUpdateQuery.onTable(db.soundReadings))
      .map((_) {});
}, retry: (_, _) => null);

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
