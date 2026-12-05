import 'dart:io';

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
}
