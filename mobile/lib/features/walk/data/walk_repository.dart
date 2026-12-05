import 'package:drift/drift.dart' as drift;

import '../../../core/db/app_database.dart' as db;
import '../domain/path_distance.dart';
import 'reading_repository.dart';

/// Creates, closes and lists walk sessions.
class WalkRepository {
  WalkRepository(this._db);

  final db.AppDatabase _db;

  /// Starts a session at [startedAt] and returns its id.
  Future<int> createSession(DateTime startedAt) {
    return _db
        .into(_db.walkSessions)
        .insert(db.WalkSessionsCompanion.insert(startedAt: startedAt));
  }

  /// Closes the session: stores [endedAt], the path distance through its
  /// readings (oldest first) and their energy-averaged dB. Returns the
  /// updated session. Throws [ArgumentError] if the session does not exist.
  Future<db.WalkSession> closeSession(int id, DateTime endedAt) async {
    final readings =
        await (_db.select(_db.soundReadings)
              ..where((t) => t.sessionId.equals(id))
              ..orderBy([
                (t) => drift.OrderingTerm.asc(t.recordedAt),
                (t) => drift.OrderingTerm.asc(t.id),
              ]))
            .get();
    final distance = pathDistanceM([
      for (final r in readings) (lat: r.latitude, lng: r.longitude),
    ]);
    final avg = energyAverageDb([for (final r in readings) r.dbAvg]);
    final rows =
        await (_db.update(
          _db.walkSessions,
        )..where((t) => t.id.equals(id))).write(
          db.WalkSessionsCompanion(
            endedAt: drift.Value(endedAt),
            distanceMeters: drift.Value(distance),
            avgDb: drift.Value(avg),
          ),
        );
    if (rows == 0) {
      throw ArgumentError.value(id, 'id', 'No walk session with this id');
    }
    return (await getById(id))!;
  }

  Future<db.WalkSession?> getById(int id) {
    return (_db.select(
      _db.walkSessions,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  /// All sessions, newest first.
  Future<List<db.WalkSession>> listSessions() => _query().get();

  /// Emits all sessions, newest first, whenever the table changes.
  Stream<List<db.WalkSession>> watchSessions() => _query().watch();

  drift.SimpleSelectStatement<db.$WalkSessionsTable, db.WalkSession> _query() {
    return _db.select(_db.walkSessions)..orderBy([
      (t) => drift.OrderingTerm.desc(t.startedAt),
      (t) => drift.OrderingTerm.desc(t.id),
    ]);
  }
}
