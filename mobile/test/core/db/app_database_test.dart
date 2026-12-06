import 'package:drift/drift.dart' show OrderingTerm, Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/db/app_database.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;

  setUp(() => db = AppDatabase.memory());
  tearDown(() => db.close());

  final t = DateTime.utc(2025, 1, 1, 12);

  Future<int> insertSession() => db
      .into(db.walkSessions)
      .insert(WalkSessionsCompanion.insert(startedAt: t));

  Future<int> insertReading(int? sessionId) => db
      .into(db.soundReadings)
      .insert(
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

  Future<int> insertSpot() => db
      .into(db.spots)
      .insert(
        SpotsCompanion.insert(
          title: 'Fountain',
          latitude: 1.5,
          longitude: 2.5,
          createdAt: t,
        ),
      );

  Future<int> insertWaypoint(int spotId) => db
      .into(db.spot3dWaypoints)
      .insert(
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
    final row = await (db.select(
      db.walkSessions,
    )..where((s) => s.id.equals(id))).getSingle();
    expect(row.startedAt.toUtc(), t);
    expect(row.endedAt, isNull);
    expect(row.distanceMeters, 0);
  });

  test('inserts and reads a sound reading', () async {
    final sid = await insertSession();
    final id = await insertReading(sid);
    final row = await (db.select(
      db.soundReadings,
    )..where((r) => r.id.equals(id))).getSingle();
    expect(row.sessionId, sid);
    expect(row.dbAvg, 55);
    expect(row.latitude, 1.5);
  });

  test('sound reading accepts a null session_id', () async {
    final id = await insertReading(null);
    final row = await (db.select(
      db.soundReadings,
    )..where((r) => r.id.equals(id))).getSingle();
    expect(row.sessionId, isNull);
  });

  test('inserts and reads a spot', () async {
    final id = await insertSpot();
    final row = await (db.select(
      db.spots,
    )..where((s) => s.id.equals(id))).getSingle();
    expect(row.title, 'Fountain');
    expect(row.photoPath, isNull);
  });

  test('inserts and reads a spot waypoint', () async {
    final spotId = await insertSpot();
    final id = await insertWaypoint(spotId);
    final row = await (db.select(
      db.spot3dWaypoints,
    )..where((w) => w.id.equals(id))).getSingle();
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

  test('stores now_db on a sound reading', () async {
    final id = await db
        .into(db.soundReadings)
        .insert(
          SoundReadingsCompanion.insert(
            latitude: 1.5,
            longitude: 2.5,
            accuracyM: 8,
            dbAvg: 55,
            dbMin: 40,
            dbMax: 70,
            recordedAt: t,
            nowDb: const Value(61.5),
          ),
        );
    final row = await (db.select(
      db.soundReadings,
    )..where((r) => r.id.equals(id))).getSingle();
    expect(row.nowDb, 61.5);
  });

  group('migration', () {
    // Schema version 1 exactly as drift created it before `now_db` existed.
    const v1Schema = [
      'CREATE TABLE "walk_sessions" ('
          '"id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
          '"started_at" INTEGER NOT NULL, '
          '"ended_at" INTEGER NULL, '
          '"distance_meters" REAL NOT NULL DEFAULT 0, '
          '"avg_db" REAL NULL)',
      'CREATE TABLE "sound_readings" ('
          '"id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
          '"session_id" INTEGER NULL REFERENCES walk_sessions (id) '
          'ON DELETE CASCADE, '
          '"latitude" REAL NOT NULL, '
          '"longitude" REAL NOT NULL, '
          '"accuracy_m" REAL NOT NULL, '
          '"db_avg" REAL NOT NULL, '
          '"db_min" REAL NOT NULL, '
          '"db_max" REAL NOT NULL, '
          '"recorded_at" INTEGER NOT NULL)',
      'CREATE TABLE "spots" ('
          '"id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
          '"title" TEXT NOT NULL, '
          '"tag" TEXT NULL, '
          '"notes" TEXT NULL, '
          '"latitude" REAL NOT NULL, '
          '"longitude" REAL NOT NULL, '
          '"heading_deg" REAL NULL, '
          '"db_avg" REAL NULL, '
          '"photo_path" TEXT NULL, '
          '"glb_path" TEXT NULL, '
          '"glb_size_bytes" INTEGER NULL, '
          '"created_at" INTEGER NOT NULL)',
      'CREATE TABLE "spot3d_waypoints" ('
          '"id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
          '"spot_id" INTEGER NOT NULL REFERENCES spots (id) '
          'ON DELETE CASCADE, '
          '"pos_x" REAL NOT NULL, '
          '"pos_y" REAL NOT NULL, '
          '"pos_z" REAL NOT NULL, '
          '"db_value" REAL NOT NULL, '
          '"offset_ms" INTEGER NOT NULL)',
      'CREATE INDEX idx_sound_readings_recorded_at '
          'ON sound_readings (recorded_at)',
      'CREATE INDEX idx_sound_readings_lat_lng '
          'ON sound_readings (latitude, longitude)',
      'CREATE INDEX idx_spots_tag ON spots (tag)',
      'CREATE INDEX idx_spot_3d_waypoints_spot_id '
          'ON spot3d_waypoints (spot_id)',
    ];
    final recordedSeconds = t.millisecondsSinceEpoch ~/ 1000;

    Future<AppDatabase> openV1WithRows() async {
      final legacy = AppDatabase.forExecutor(
        NativeDatabase.memory(
          setup: (raw) {
            for (final statement in v1Schema) {
              raw.execute(statement);
            }
            raw.execute(
              'INSERT INTO walk_sessions (started_at) '
              'VALUES ($recordedSeconds)',
            );
            for (final avg in [50.0, 60.0]) {
              raw.execute(
                'INSERT INTO sound_readings (session_id, latitude, '
                'longitude, accuracy_m, db_avg, db_min, db_max, recorded_at) '
                'VALUES (1, 1.5, 2.5, 8, $avg, 40, 70, $recordedSeconds)',
              );
            }
            raw.execute('PRAGMA user_version = 1');
          },
        ),
      );
      return legacy;
    }

    test('schema version is 2', () {
      expect(db.schemaVersion, 2);
    });

    test('a v1 database opens as v2, keeps its rows, now_db is null', () async {
      final migrated = await openV1WithRows();
      addTearDown(migrated.close);

      final rows = await (migrated.select(
        migrated.soundReadings,
      )..orderBy([(r) => OrderingTerm.asc(r.id)])).get();
      expect(rows, hasLength(2));
      expect(rows.map((r) => r.dbAvg), [50.0, 60.0]);
      expect(rows.map((r) => r.sessionId), [1, 1]);
      expect(rows.map((r) => r.recordedAt.toUtc()), [t, t]);
      expect(rows.map((r) => r.nowDb), [null, null]);
      expect(await migrated.select(migrated.walkSessions).get(), hasLength(1));

      final version = await migrated
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.read<int>('user_version'), 2);
    });

    test('migrated sound_readings matches a fresh v2 table', () async {
      final migrated = await openV1WithRows();
      addTearDown(migrated.close);

      Future<List<String>> columns(AppDatabase d) async {
        final info = await d
            .customSelect('PRAGMA table_info(sound_readings)')
            .get();
        return [
          for (final c in info)
            '${c.read<String>('name')} ${c.read<String>('type')} '
                'notnull=${c.read<int>('notnull')}',
        ];
      }

      expect(await columns(migrated), await columns(db));
      expect(await columns(migrated), contains('now_db REAL notnull=0'));
    });

    test('a migrated database accepts new readings with now_db', () async {
      final migrated = await openV1WithRows();
      addTearDown(migrated.close);

      final id = await migrated
          .into(migrated.soundReadings)
          .insert(
            SoundReadingsCompanion.insert(
              sessionId: const Value(1),
              latitude: 1.5,
              longitude: 2.5,
              accuracyM: 8,
              dbAvg: 55,
              dbMin: 40,
              dbMax: 70,
              recordedAt: t,
              nowDb: const Value(58.25),
            ),
          );
      final row = await (migrated.select(
        migrated.soundReadings,
      )..where((r) => r.id.equals(id))).getSingle();
      expect(row.nowDb, 58.25);
    });
  });
}
