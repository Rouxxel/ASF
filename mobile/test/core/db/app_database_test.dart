import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/db/app_database.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.memory());
  tearDown(() => db.close());

  final t = DateTime.utc(2025, 1, 1, 12);

  Future<int> insertSession() => db.into(db.walkSessions).insert(
        WalkSessionsCompanion.insert(startedAt: t),
      );

  Future<int> insertReading(int? sessionId) =>
      db.into(db.soundReadings).insert(
            SoundReadingsCompanion.insert(
              sessionId: Value(sessionId),
              latitude: 1.5,
              longitude: 2.5,
              accuracyM: 8,
              dbAvg: 55,
              dbMin: 40,
              dbMax: 70,
              recordedAt: t,
            ),
          );

  Future<int> insertSpot() => db.into(db.spots).insert(
        SpotsCompanion.insert(
          title: 'Fountain',
          latitude: 1.5,
          longitude: 2.5,
          createdAt: t,
        ),
      );

  Future<int> insertWaypoint(int spotId) =>
      db.into(db.spot3dWaypoints).insert(
            Spot3dWaypointsCompanion.insert(
              spotId: spotId,
              posX: 0.1,
              posY: 0.2,
              posZ: 0.3,
              dbValue: 60,
              offsetMs: 500,
            ),
          );

  test('inserts and reads a walk session', () async {
    final id = await insertSession();
    final row = await (db.select(db.walkSessions)
          ..where((s) => s.id.equals(id)))
        .getSingle();
    expect(row.startedAt.toUtc(), t);
    expect(row.endedAt, isNull);
    expect(row.distanceMeters, 0);
  });

  test('inserts and reads a sound reading', () async {
    final sid = await insertSession();
    final id = await insertReading(sid);
    final row = await (db.select(db.soundReadings)
          ..where((r) => r.id.equals(id)))
        .getSingle();
    expect(row.sessionId, sid);
    expect(row.dbAvg, 55);
    expect(row.latitude, 1.5);
  });

  test('sound reading accepts a null session_id', () async {
    final id = await insertReading(null);
    final row = await (db.select(db.soundReadings)
          ..where((r) => r.id.equals(id)))
        .getSingle();
    expect(row.sessionId, isNull);
  });

  test('inserts and reads a spot', () async {
    final id = await insertSpot();
    final row =
        await (db.select(db.spots)..where((s) => s.id.equals(id))).getSingle();
    expect(row.title, 'Fountain');
    expect(row.photoPath, isNull);
  });

  test('inserts and reads a spot waypoint', () async {
    final spotId = await insertSpot();
    final id = await insertWaypoint(spotId);
    final row = await (db.select(db.spot3dWaypoints)
          ..where((w) => w.id.equals(id)))
        .getSingle();
    expect(row.spotId, spotId);
    expect(row.offsetMs, 500);
  });

  test('deleting a session deletes its readings only', () async {
    final sid = await insertSession();
    await insertReading(sid);
    await insertReading(sid);
    await insertReading(null);

    await (db.delete(db.walkSessions)..where((s) => s.id.equals(sid))).go();

    final remaining = await db.select(db.soundReadings).get();
    expect(remaining, hasLength(1));
    expect(remaining.single.sessionId, isNull);
  });

  test('deleting a spot deletes its waypoints', () async {
    final spotId = await insertSpot();
    await insertWaypoint(spotId);
    await insertWaypoint(spotId);

    await (db.delete(db.spots)..where((s) => s.id.equals(spotId))).go();

    expect(await db.select(db.spot3dWaypoints).get(), isEmpty);
  });

  test('rejects a waypoint for a missing spot (foreign keys on)', () async {
    expect(insertWaypoint(999), throwsA(anything));
  });
}
