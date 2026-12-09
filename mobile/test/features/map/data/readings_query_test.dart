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

  test(
    'the date range is applied in SQL, inclusive of both local days',
    () async {
      await insert(1, DateTime(2024, 11, 30, 23, 59, 59));
      await insert(2, DateTime(2024, 12, 1));
      await insert(3, DateTime(2024, 12, 15, 12));
      await insert(4, DateTime(2024, 12, 31, 23, 59, 59));
      await insert(5, DateTime(2025, 1, 1));
      final filter = MapFilter(
        fromDate: DateTime(2024, 12, 1),
        toDate: DateTime(2024, 12, 31),
      );
      expect(await run(filter), [2, 3, 4]);

      // A filter whose Dart check accepts everything still gets only the rows
      // inside the range, so the bounds are applied by the SQL query.
      final sqlOnly = _AcceptAllInDart(
        fromDate: DateTime(2024, 12, 1),
        toDate: DateTime(2024, 12, 31),
      );
      expect(await run(sqlOnly), [2, 3, 4]);
    },
  );

  test('open-ended date ranges', () async {
    await insert(1, DateTime(2024, 5, 9, 23));
    await insert(2, DateTime(2024, 5, 10, 1));
    await insert(3, DateTime(2024, 5, 11, 1));
    expect(await run(MapFilter(fromDate: DateTime(2024, 5, 10))), [2, 3]);
    expect(await run(MapFilter(toDate: DateTime(2024, 5, 10))), [1, 2]);
  });

  test('time range, months and day kind are applied', () async {
    await insert(1, DateTime(2024, 12, 7, 23, 30)); // Dec Saturday night
    await insert(2, DateTime(2024, 12, 8, 2, 59)); // Dec Sunday early
    await insert(3, DateTime(2024, 12, 8, 3)); // end is exclusive
    await insert(4, DateTime(2024, 12, 6, 23, 30)); // Friday
    await insert(5, DateTime(2024, 11, 30, 23, 30)); // November Saturday
    expect(
      await run(
        MapFilter(
          timeRange: TimeOfDayRange(startMinutes: 22 * 60, endMinutes: 3 * 60),
          months: {12},
          dayKind: DayKind.weekends,
        ),
      ),
      [1, 2],
    );
  });
}

/// Leaves all filtering to SQL by accepting every row in Dart.
class _AcceptAllInDart extends MapFilter {
  _AcceptAllInDart({super.fromDate, super.toDate});

  @override
  bool matchesReading(double dbAvg, DateTime timestamp) => true;
}
