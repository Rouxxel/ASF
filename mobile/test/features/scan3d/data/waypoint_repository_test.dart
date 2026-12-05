import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/db/app_database.dart' as db;
import 'package:mobile/features/scan3d/data/waypoint_repository.dart';

void main() {
  late db.AppDatabase database;
  late WaypointRepository repo;

  setUp(() {
    database = db.AppDatabase.memory();
    repo = WaypointRepository(database);
  });

  tearDown(() => database.close());

  Future<int> createSpot(String title) {
    return database
        .into(database.spots)
        .insert(
          db.SpotsCompanion.insert(
            title: title,
            latitude: 1,
            longitude: 2,
            createdAt: DateTime(2025, 3, 4),
          ),
        );
  }

  List<Waypoint> sample(int spotId, int count) => [
    // Reverse order so sorting by offset is observable.
    for (var i = count - 1; i >= 0; i--)
      Waypoint(
        spotId: spotId,
        x: i * 0.1,
        y: i * 0.2,
        z: i * 0.3,
        dbValue: 40 + i / 10,
        offsetMs: i * 500,
      ),
  ];

  test('inserts 120 waypoints and reads them back ordered by offset', () async {
    final spotId = await createSpot('A');
    await repo.insertAll(sample(spotId, 120));

    final result = await repo.listBySpot(spotId);

    expect(result, hasLength(120));
    expect(result.map((w) => w.offsetMs), [
      for (var i = 0; i < 120; i++) i * 500,
    ]);
    expect(result.every((w) => w.id != null), isTrue);
    expect(result[3].x, 0.30000000000000004);
    expect(result[3].dbValue, 40.3);
    expect(result[3].spotId, spotId);
  });

  test('lists only the waypoints of the requested spot', () async {
    final a = await createSpot('A');
    final b = await createSpot('B');
    await repo.insertAll([...sample(a, 3), ...sample(b, 5)]);

    expect(await repo.listBySpot(a), hasLength(3));
    expect(await repo.listBySpot(b), hasLength(5));
  });

  test('inserting an empty list is a no-op', () async {
    final spotId = await createSpot('A');
    await repo.insertAll(const []);
    expect(await repo.listBySpot(spotId), isEmpty);
  });

  test('deleting the spot removes its waypoints', () async {
    final a = await createSpot('A');
    final b = await createSpot('B');
    await repo.insertAll([...sample(a, 10), ...sample(b, 4)]);

    await (database.delete(database.spots)..where((t) => t.id.equals(a))).go();

    expect(await repo.listBySpot(a), isEmpty);
    expect(await repo.listBySpot(b), hasLength(4));
  });

  test('inserting for a missing spot fails the foreign key', () async {
    await expectLater(repo.insertAll(sample(999, 1)), throwsA(anything));
  });
}
