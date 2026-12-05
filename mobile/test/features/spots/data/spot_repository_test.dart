import 'dart:io';

import 'package:mobile/core/db/app_database.dart' as db;
import 'package:mobile/core/services/app_paths.dart';
import 'package:mobile/features/spots/data/spot_repository.dart';
import 'package:mobile/features/spots/domain/spot.dart';
import 'package:mobile/features/spots/domain/spot_tag.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late db.AppDatabase database;
  late Directory tmp;
  late SpotRepository repo;

  setUp(() async {
    database = db.AppDatabase.memory();
    tmp = await Directory.systemTemp.createTemp('spot_repo_test');
    repo = SpotRepository(database, AppPaths(tmp.path));
  });

  tearDown(() async {
    await database.close();
    await tmp.delete(recursive: true);
  });

  final created = DateTime.utc(2025, 3, 4, 5, 6, 7);

  Spot full() => Spot(
    title: 'Quiet corner',
    tag: SpotTag.study,
    notes: 'Near the window',
    latitude: 48.8566,
    longitude: 2.3522,
    headingDeg: 123.5,
    dbAvg: 41.2,
    photoPath: 'photos/a.jpg',
    glbPath: 'models/a.glb',
    glbSizeBytes: 2048,
    createdAt: created,
  );

  test('create then read returns equal values for all columns', () async {
    final saved = await repo.create(full());
    expect(saved.id, isNotNull);
    final read = await repo.getById(saved.id!);
    expect(read, saved);
    expect(read!.title, 'Quiet corner');
    expect(read.tag, SpotTag.study);
    expect(read.notes, 'Near the window');
    expect(read.latitude, 48.8566);
    expect(read.longitude, 2.3522);
    expect(read.headingDeg, 123.5);
    expect(read.dbAvg, 41.2);
    expect(read.photoPath, 'photos/a.jpg');
    expect(read.glbPath, 'models/a.glb');
    expect(read.glbSizeBytes, 2048);
    expect(read.createdAt.isAtSameMomentAs(created), isTrue);
  });

  test(
    'nullable columns round trip as null and custom tags are kept',
    () async {
      final saved = await repo.create(
        Spot(
          title: 'Bench',
          tag: const SpotTag('Breezy Bench'),
          latitude: 1,
          longitude: 2,
          createdAt: created,
        ),
      );
      final read = (await repo.getById(saved.id!))!;
      expect(read.tag, const SpotTag('Breezy Bench'));
      expect(read.tag!.isPreset, isFalse);
      expect(read.notes, isNull);
      expect(read.photoPath, isNull);
    },
  );

  test('getById returns null for a missing id', () async {
    expect(await repo.getById(999), isNull);
  });

  test('update changes stored values', () async {
    final saved = await repo.create(full());
    final changed = Spot(
      id: saved.id,
      title: 'Renamed',
      tag: SpotTag.cafe,
      latitude: 1,
      longitude: 2,
      createdAt: saved.createdAt,
    );
    await repo.update(changed);
    expect(await repo.getById(saved.id!), changed);
  });

  test('update rejects missing id and unknown spot', () async {
    expect(() => repo.update(full()), throwsArgumentError);
    expect(
      () => repo.update(
        Spot(id: 77, title: 't', latitude: 0, longitude: 0, createdAt: created),
      ),
      throwsArgumentError,
    );
  });

  test('delete removes the row, its waypoints and its files', () async {
    final photo = File(p.join(tmp.path, 'photos', 'a.jpg'))
      ..createSync(recursive: true);
    final glb = File(p.join(tmp.path, 'models', 'a.glb'))
      ..createSync(recursive: true);
    final saved = await repo.create(full());
    await database
        .into(database.spot3dWaypoints)
        .insert(
          db.Spot3dWaypointsCompanion.insert(
            spotId: saved.id!,
            posX: 0,
            posY: 0,
            posZ: 0,
            dbValue: 40,
            offsetMs: 0,
          ),
        );

    await repo.delete(saved.id!);

    expect(await repo.getById(saved.id!), isNull);
    expect(await database.select(database.spot3dWaypoints).get(), isEmpty);
    expect(photo.existsSync(), isFalse);
    expect(glb.existsSync(), isFalse);
  });

  test('delete succeeds when files are already gone', () async {
    final saved = await repo.create(full());
    await repo.delete(saved.id!);
    expect(await repo.getById(saved.id!), isNull);
    await repo.delete(saved.id!);
  });

  test('watchAll emits after insert', () async {
    final emissions = <List<Spot>>[];
    final sub = repo.watchAll().listen(emissions.add);
    await pumpEventQueue();
    expect(emissions.last, isEmpty);

    final saved = await repo.create(full());
    await pumpEventQueue();
    expect(emissions.last, [saved]);
    await sub.cancel();
  });
}
