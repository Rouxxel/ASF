import 'dart:io';

import 'package:drift/drift.dart' show Table, TableInfo, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/db/app_database.dart' as db;
import 'package:mobile/core/services/app_paths.dart';
import 'package:mobile/features/storage/data/storage_actions.dart';
import 'package:mobile/features/storage/data/storage_usage.dart';
import 'package:path/path.dart' as p;

void main() {
  late db.AppDatabase database;
  late Directory tmp;
  late StorageActions actions;
  late int scannedSpotId;
  late int photoSpotId;

  bool exists(String relative) => File(p.join(tmp.path, relative)).existsSync();

  Future<void> write(String relative) async {
    final file = File(p.join(tmp.path, relative));
    await file.parent.create(recursive: true);
    await file.writeAsBytes(List.filled(16, 1));
  }

  Future<int> count(TableInfo<Table, dynamic> table) async =>
      (await database.select(table).get()).length;

  setUp(() async {
    database = db.AppDatabase.memory();
    tmp = await Directory.systemTemp.createTemp('storage_actions_test');
    actions = StorageActions(database, AppPaths(tmp.path));

    final walk = await database
        .into(database.walkSessions)
        .insert(
          db.WalkSessionsCompanion.insert(startedAt: DateTime(2025, 1, 1)),
        );
    for (final session in [walk, walk, null]) {
      await database
          .into(database.soundReadings)
          .insert(
            db.SoundReadingsCompanion.insert(
              sessionId: Value(session),
              latitude: 1,
              longitude: 2,
              accuracyM: 5,
              dbAvg: 50,
              dbMin: 40,
              dbMax: 60,
              recordedAt: DateTime(2025, 1, 1, 10),
            ),
          );
    }
    scannedSpotId = await database
        .into(database.spots)
        .insert(
          db.SpotsCompanion.insert(
            title: 'Library',
            latitude: 1,
            longitude: 2,
            photoPath: const Value('photos/a.jpg'),
            glbPath: const Value('scans/a.glb'),
            glbSizeBytes: const Value(16),
            createdAt: DateTime(2025, 1, 2),
          ),
        );
    photoSpotId = await database
        .into(database.spots)
        .insert(
          db.SpotsCompanion.insert(
            title: 'Park',
            latitude: 3,
            longitude: 4,
            photoPath: const Value('photos/b.jpg'),
            createdAt: DateTime(2025, 1, 3),
          ),
        );
    for (var i = 0; i < 2; i++) {
      await database
          .into(database.spot3dWaypoints)
          .insert(
            db.Spot3dWaypointsCompanion.insert(
              spotId: scannedSpotId,
              posX: 0,
              posY: 0,
              posZ: i.toDouble(),
              dbValue: 55,
              offsetMs: i * 100,
            ),
          );
    }
    for (final f in [
      'photos/a.jpg',
      'photos/b.jpg',
      'scans/a.glb',
      'scans/orphan.GLB',
      'scans/readme.txt',
      'tile_cache/x/tile1',
      'other/keep.bin',
    ]) {
      await write(f);
    }
  });

  tearDown(() async {
    await database.close();
    await tmp.delete(recursive: true);
  });

  test('deleteWalkData removes all walks and readings only', () async {
    await actions.deleteWalkData();

    expect(await count(database.walkSessions), 0);
    expect(await count(database.soundReadings), 0);
    expect(await count(database.spots), 2);
    expect(await count(database.spot3dWaypoints), 2);
    final counts = await countWalkData(database);
    expect(counts.walks, 0);
    expect(counts.readings, 0);
    for (final f in [
      'photos/a.jpg',
      'photos/b.jpg',
      'scans/a.glb',
      'scans/orphan.GLB',
      'tile_cache/x/tile1',
      'other/keep.bin',
    ]) {
      expect(exists(f), isTrue, reason: f);
    }
  });

  test(
    'deleteScans removes glb files, waypoints and scan fields only',
    () async {
      await actions.deleteScans();

      expect(exists('scans/a.glb'), isFalse);
      expect(exists('scans/orphan.GLB'), isFalse);
      expect(exists('scans/readme.txt'), isTrue);
      expect(exists('photos/a.jpg'), isTrue);
      expect(exists('photos/b.jpg'), isTrue);
      expect(exists('tile_cache/x/tile1'), isTrue);
      expect(exists('other/keep.bin'), isTrue);

      expect(await count(database.spot3dWaypoints), 0);
      final spots = await database.select(database.spots).get();
      expect(
        spots.map((s) => s.id),
        unorderedEquals([scannedSpotId, photoSpotId]),
      );
      final scanned = spots.firstWhere((s) => s.id == scannedSpotId);
      expect(scanned.glbPath, isNull);
      expect(scanned.glbSizeBytes, isNull);
      expect(scanned.photoPath, 'photos/a.jpg');
      expect(scanned.title, 'Library');
      expect(await count(database.walkSessions), 1);
      expect(await count(database.soundReadings), 3);
    },
  );

  test('deleteAllData removes every table row and data folder', () async {
    await actions.deleteAllData();

    expect(await count(database.walkSessions), 0);
    expect(await count(database.soundReadings), 0);
    expect(await count(database.spots), 0);
    expect(await count(database.spot3dWaypoints), 0);
    for (final f in [
      'photos/a.jpg',
      'photos/b.jpg',
      'scans/a.glb',
      'scans/orphan.GLB',
      'scans/readme.txt',
      'tile_cache/x/tile1',
    ]) {
      expect(exists(f), isFalse, reason: f);
    }
    expect(
      Directory(p.join(tmp.path, 'tile_cache', 'x')).existsSync(),
      isFalse,
    );
    expect(exists('other/keep.bin'), isTrue);
  });

  test('actions succeed when folders and files are missing', () async {
    await tmp.delete(recursive: true);
    await tmp.create();

    await actions.deleteScans();
    await actions.deleteAllData();
    await actions.deleteWalkData();

    expect(await count(database.spots), 0);
  });
}
