import 'package:drift/drift.dart' as drift;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart' as db;
import '../../../core/db/database_provider.dart';

/// One camera position of a 3D scan with the sound level at that moment.
class Waypoint {
  const Waypoint({
    this.id,
    required this.spotId,
    required this.x,
    required this.y,
    required this.z,
    required this.dbValue,
    required this.offsetMs,
  });

  /// Null until the waypoint is stored.
  final int? id;
  final int spotId;
  final double x;
  final double y;
  final double z;
  final double dbValue;

  /// Milliseconds since the scan started.
  final int offsetMs;

  @override
  bool operator ==(Object other) =>
      other is Waypoint &&
      other.id == id &&
      other.spotId == spotId &&
      other.x == x &&
      other.y == y &&
      other.z == z &&
      other.dbValue == dbValue &&
      other.offsetMs == offsetMs;

  @override
  int get hashCode => Object.hash(id, spotId, x, y, z, dbValue, offsetMs);

  @override
  String toString() =>
      'Waypoint(id: $id, spotId: $spotId, x: $x, y: $y, z: $z, '
      'dbValue: $dbValue, offsetMs: $offsetMs)';
}

/// Stores the waypoints of 3D scans. Deleting a spot removes its waypoints.
class WaypointRepository {
  WaypointRepository(this._db);

  final db.AppDatabase _db;

  /// Inserts all [waypoints] in one batch (any `id` is ignored).
  Future<void> insertAll(List<Waypoint> waypoints) async {
    if (waypoints.isEmpty) return;
    await _db.batch((batch) {
      batch.insertAll(_db.spot3dWaypoints, waypoints.map(_toCompanion));
    });
  }

  /// Returns the waypoints of [spotId], ordered by `offsetMs`.
  Future<List<Waypoint>> listBySpot(int spotId) async {
    final query = _db.select(_db.spot3dWaypoints)
      ..where((t) => t.spotId.equals(spotId))
      ..orderBy([
        (t) => drift.OrderingTerm.asc(t.offsetMs),
        (t) => drift.OrderingTerm.asc(t.id),
      ]);
    final rows = await query.get();
    return rows.map(_fromRow).toList();
  }

  db.Spot3dWaypointsCompanion _toCompanion(Waypoint w) {
    return db.Spot3dWaypointsCompanion.insert(
      spotId: w.spotId,
      posX: w.x,
      posY: w.y,
      posZ: w.z,
      dbValue: w.dbValue,
      offsetMs: w.offsetMs,
    );
  }

  Waypoint _fromRow(db.Spot3dWaypoint r) => Waypoint(
    id: r.id,
    spotId: r.spotId,
    x: r.posX,
    y: r.posY,
    z: r.posZ,
    dbValue: r.dbValue,
    offsetMs: r.offsetMs,
  );
}

final waypointRepositoryProvider = Provider<WaypointRepository>(
  (ref) => WaypointRepository(ref.watch(databaseProvider)),
);
