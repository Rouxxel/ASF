import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/db/app_database.dart' as db;
import 'package:mobile/core/services/app_paths.dart';
import 'package:mobile/features/spots/data/spot_repository.dart';
import 'package:mobile/features/spots/domain/spot.dart';
import 'package:mobile/features/storage/data/storage_usage.dart';
import 'package:path/path.dart' as p;

void main() {
  late db.AppDatabase database;
  late Directory tmp;
  late AppPaths paths;
  late SpotRepository repo;

  setUp(() async {
    database = db.AppDatabase.memory();
    tmp = await Directory.systemTemp.createTemp('storage_usage_test');
    paths = AppPaths(tmp.path);
    repo = SpotRepository(database, paths);
  });

  tearDown(() async {
    await database.close();
    await tmp.delete(recursive: true);
  });

  Future<void> write(String relative, int bytes) async {
    final file = File(p.join(tmp.path, relative));
    await file.parent.create(recursive: true);
    await file.writeAsBytes(List.filled(bytes, 1));
  }

  Spot spot(String title, {String? photo, String? glb}) => Spot(
    title: title,
    latitude: 1,
    longitude: 2,
    photoPath: photo,
    glbPath: glb,
    createdAt: DateTime.utc(2025, 1, 1),
  );

  test('sums exact bytes per spot and overall', () async {
    await write('models/a.glb', 1000);
    await write('photos/a.jpg', 200);
    await write('models/b.glb', 3000);
    final a = await repo.create(
      spot('A', photo: 'photos/a.jpg', glb: 'models/a.glb'),
    );
    final b = await repo.create(spot('B', glb: 'models/b.glb'));

    final usage = await calculateStorageUsage([a, b], paths);

    expect(usage.spots, hasLength(2));
    expect(usage.spots[0].spotId, a.id);
    expect(usage.spots[0].title, 'A');
    expect(usage.spots[0].glbBytes, 1000);
    expect(usage.spots[0].photoBytes, 200);
    expect(usage.spots[0].totalBytes, 1200);
    expect(usage.spots[1].glbBytes, 3000);
    expect(usage.spots[1].photoBytes, 0);
    expect(usage.glbBytes, 4000);
    expect(usage.photoBytes, 200);
    expect(usage.totalBytes, 4200);
  });

  test('missing files and null paths count as 0 without throwing', () async {
    await write('photos/c.jpg', 50);
    final c = await repo.create(
      spot('C', photo: 'photos/c.jpg', glb: 'models/gone.glb'),
    );
    final d = await repo.create(spot('D', photo: 'photos/gone.jpg'));
    final e = await repo.create(spot('E'));

    final usage = await calculateStorageUsage([c, d, e], paths);

    expect(usage.spots[0].glbBytes, 0);
    expect(usage.spots[0].photoBytes, 50);
    expect(usage.spots[1].totalBytes, 0);
    expect(usage.spots[2].totalBytes, 0);
    expect(usage.totalBytes, 50);
  });

  test('empty spot list gives zero usage', () async {
    final usage = await calculateStorageUsage([], paths);
    expect(usage.spots, isEmpty);
    expect(usage.totalBytes, 0);
  });

  test('includes exact database and tile cache sizes in the total', () async {
    await write('models/a.glb', 1000);
    await write('asf.sqlite', 4096);
    await write('asf.sqlite-wal', 512);
    await write('asf.sqlite-shm', 64);
    await write('asf.sqlite-journal', 8);
    await write('other.sqlite', 999);
    await write('tile_cache/a/1.tile', 300);
    await write('tile_cache/a/b/2.tile', 700);
    await write('tile_cache/index', 25);
    final a = await repo.create(spot('A', glb: 'models/a.glb'));

    final usage = await calculateStorageUsage(
      [a],
      paths,
      counts: const WalkDataCounts(walks: 2, readings: 7),
    );

    expect(usage.walkDataBytes, 4096 + 512 + 64 + 8);
    expect(usage.tileCacheBytes, 1025);
    expect(usage.walkCount, 2);
    expect(usage.readingCount, 7);
    expect(usage.totalBytes, 1000 + 4680 + 1025);
  });

  test('missing database and tile cache folder count as 0', () async {
    final usage = await calculateStorageUsage([], paths);
    expect(usage.walkDataBytes, 0);
    expect(usage.tileCacheBytes, 0);
    expect(usage.walkCount, 0);
    expect(usage.readingCount, 0);
    expect(usage.totalBytes, 0);
    expect(await directoryBytes(p.join(tmp.path, 'nope')), 0);
  });

  test('empty tables report walk data as 0 B but keep the file size', () async {
    await write('asf.sqlite', 40 * 1024);
    await write('asf.sqlite-wal', 512);
    await write('tile_cache/a/1.tile', 300);

    final usage = await calculateStorageUsage(
      [],
      paths,
      counts: await countWalkData(database),
    );

    expect(usage.walkDataBytes, 0);
    expect(usage.databaseFileBytes, 40 * 1024 + 512);
    expect(usage.totalBytes, 300);
  });

  test('a single spot or waypoint keeps the real database size', () async {
    await write('asf.sqlite', 40 * 1024);
    final a = await repo.create(spot('A'));

    final withSpot = await calculateStorageUsage(
      [a],
      paths,
      counts: await countWalkData(database),
    );
    expect(withSpot.walkDataBytes, 40 * 1024);
    expect(withSpot.totalBytes, 40 * 1024);

    const waypointOnly = WalkDataCounts(walks: 0, readings: 0, waypoints: 1);
    final withWaypoint = await calculateStorageUsage(
      [],
      paths,
      counts: waypointOnly,
    );
    expect(withWaypoint.walkDataBytes, 40 * 1024);
  });

  test('unknown counts keep the real database size', () async {
    await write('asf.sqlite', 8192);
    final usage = await calculateStorageUsage([], paths);
    expect(usage.walkDataBytes, 8192);
    expect(usage.databaseFileBytes, 8192);
  });

  test('counts spots and waypoints for the emptiness check', () async {
    final empty = await countWalkData(database);
    expect(empty.isEmpty, isTrue);
    expect(empty.spots, 0);
    expect(empty.waypoints, 0);

    final a = await repo.create(spot('A'));
    await database
        .into(database.spot3dWaypoints)
        .insert(
          db.Spot3dWaypointsCompanion.insert(
            spotId: a.id!,
            posX: 0,
            posY: 0,
            posZ: 0,
            dbValue: 55,
            offsetMs: 0,
          ),
        );

    final counts = await countWalkData(database);
    expect(counts.spots, 1);
    expect(counts.waypoints, 1);
    expect(counts.walks, 0);
    expect(counts.isEmpty, isFalse);
  });

  test('counts walks and readings in the database', () async {
    expect((await countWalkData(database)).walks, 0);
    final walk = await database
        .into(database.walkSessions)
        .insert(db.WalkSessionsCompanion.insert(startedAt: DateTime(2025)));
    await database
        .into(database.walkSessions)
        .insert(db.WalkSessionsCompanion.insert(startedAt: DateTime(2025, 2)));
    for (var i = 0; i < 3; i++) {
      await database
          .into(database.soundReadings)
          .insert(
            db.SoundReadingsCompanion.insert(
              sessionId: Value(i == 0 ? null : walk),
              latitude: 1,
              longitude: 2,
              accuracyM: 5,
              dbAvg: 50,
              dbMin: 40,
              dbMax: 60,
              recordedAt: DateTime(2025, 1, 1, 0, i),
            ),
          );
    }

    final counts = await countWalkData(database);
    expect(counts.walks, 2);
    expect(counts.readings, 3);
  });
}
