import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/db/app_database.dart';
import 'package:mobile/features/map/data/readings_query.dart';
import 'package:mobile/features/map/domain/map_filter.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.memory());
  tearDown(() => db.close());

  const bounds = ReadingBounds(south: 0, north: 20, west: 0, east: 20);

  Future<void> insert(double dbAvg, DateTime at) => db
      .into(db.soundReadings)
      .insert(
        SoundReadingsCompanion.insert(
          sessionId: const Value(null),
          latitude: 10,
          longitude: 10,
          accuracyM: 5,
          dbAvg: dbAvg,
          dbMin: dbAvg - 5,
          dbMax: dbAvg + 5,
          recordedAt: at,
        ),
      );

  Future<List<double>> run(MapFilter? filter) async => [
    for (final r in await queryReadings(db, bounds, filter: filter)) r.dbAvg,
  ];

  test('no filter returns every reading', () async {
    await insert(40, DateTime(2026, 1, 1, 8));
    await insert(80, DateTime(2026, 1, 1, 23));
    expect(await run(null), [40, 80]);
  });

  test('readings above maxDb are excluded', () async {
    await insert(40, DateTime(2026, 1, 1, 8));
    await insert(60, DateTime(2026, 1, 1, 9));
    await insert(80, DateTime(2026, 1, 1, 10));
    expect(await run(MapFilter(maxDb: 60)), [40, 60]);
  });

  test(
    'readings outside the selected local time windows are excluded',
    () async {
      await insert(41, DateTime(2026, 1, 1, 8));
      await insert(42, DateTime(2026, 1, 1, 14));
      await insert(43, DateTime(2026, 1, 1, 18));
      await insert(44, DateTime(2026, 1, 1, 23));
      expect(
        await run(MapFilter(windows: {TimeWindow.morning, TimeWindow.night})),
        [41, 44],
      );
    },
  );

  test('maxDb and windows combine', () async {
    await insert(41, DateTime(2026, 1, 1, 8));
    await insert(90, DateTime(2026, 1, 1, 8));
    await insert(42, DateTime(2026, 1, 1, 14));
    expect(await run(MapFilter(maxDb: 50, windows: {TimeWindow.morning})), [
      41,
    ]);
  });
}
