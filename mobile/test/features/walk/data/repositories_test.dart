import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/db/app_database.dart' as db;
import 'package:mobile/features/sensing/domain/paired_reading.dart';
import 'package:mobile/features/walk/data/reading_repository.dart';
import 'package:mobile/features/walk/data/walk_repository.dart';
import 'package:mobile/features/walk/domain/path_distance.dart';

void main() {
  late db.AppDatabase database;
  late WalkRepository walks;
  late ReadingRepository readings;

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    database = db.AppDatabase.memory();
    walks = WalkRepository(database);
    readings = ReadingRepository(database);
  });

  tearDown(() => database.close());

  final t0 = DateTime(2025, 3, 4, 10);

  PairedReading reading(double lat, double lon, double dbAvg, int sec) =>
      PairedReading(
        lat: lat,
        lon: lon,
        accuracyM: 5,
        dbAvg: dbAvg,
        dbMin: dbAvg - 2,
        dbMax: dbAvg + 2,
        recordedAt: t0.add(Duration(seconds: sec)),
      );

  test(
    'closing a session stores energy-averaged dB, distance and end',
    () async {
      final id = await walks.createSession(t0);
      await readings.insert(reading(40.0, -3.0, 40, 0), sessionId: id);
      await readings.insert(reading(40.001, -3.0, 50, 3), sessionId: id);
      await readings.insert(reading(40.002, -3.0, 60, 6), sessionId: id);
      // Not part of the session.
      await readings.insert(reading(41.0, -3.0, 90, 9));

      final end = t0.add(const Duration(minutes: 1));
      final closed = await walks.closeSession(id, end);

      // 10*log10((1e4 + 1e5 + 1e6) / 3)
      expect(closed.avgDb, closeTo(55.68, 0.01));
      expect(closed.avgDb, isNot(closeTo(50, 1)));
      expect(closed.endedAt, end);
      expect(
        closed.distanceMeters,
        closeTo(
          pathDistanceM([
            (lat: 40.0, lng: -3.0),
            (lat: 40.001, lng: -3.0),
            (lat: 40.002, lng: -3.0),
          ]),
          0.001,
        ),
      );
      expect(closed.distanceMeters, greaterThan(200));
    },
  );

  test('closing an empty session leaves avg null and distance 0', () async {
    final id = await walks.createSession(t0);
    final closed = await walks.closeSession(id, t0);
    expect(closed.avgDb, isNull);
    expect(closed.distanceMeters, 0);
  });

  test('closing an unknown session throws', () {
    expect(() => walks.closeSession(999, t0), throwsArgumentError);
  });

  test('lists sessions newest first', () async {
    final a = await walks.createSession(t0);
    final b = await walks.createSession(t0.add(const Duration(hours: 1)));
    final list = await walks.listSessions();
    expect(list.map((s) => s.id), [b, a]);
  });

  test('bounding box query returns only readings inside it', () async {
    await readings.insert(reading(40.0, -3.0, 50, 0));
    await readings.insert(reading(40.5, -3.0, 51, 1));
    await readings.insert(reading(40.0, -2.0, 52, 2));

    final inside = await readings
        .watchReadings(minLat: 39.9, maxLat: 40.1, minLng: -3.1, maxLng: -2.9)
        .first;
    expect(inside.map((r) => r.dbAvg), [50]);

    final timed = await readings
        .watchReadings(from: t0.add(const Duration(seconds: 1)))
        .first;
    expect(timed.map((r) => r.dbAvg), [51, 52]);
  });

  test('watch stream emits after a new insert', () async {
    final stream = readings.watchReadings();
    final emissions = expectLater(
      stream.map((l) => l.length),
      emitsInOrder([0, 1]),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await readings.insert(reading(40.0, -3.0, 50, 0));
    await emissions;
  });
}
