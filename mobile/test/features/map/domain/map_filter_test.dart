import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/map/domain/map_filter.dart';
import 'package:mobile/features/map/presentation/filter_providers.dart';

DateTime at(int h, int m) => DateTime(2024, 5, 10, h, m);

void main() {
  group('TimeWindow.of boundaries (local time)', () {
    test(
      '04:59 is night',
      () => expect(TimeWindow.of(at(4, 59)), TimeWindow.night),
    );
    test(
      '05:00 is morning',
      () => expect(TimeWindow.of(at(5, 0)), TimeWindow.morning),
    );
    test(
      '11:59 is morning',
      () => expect(TimeWindow.of(at(11, 59)), TimeWindow.morning),
    );
    test(
      '12:00 is afternoon',
      () => expect(TimeWindow.of(at(12, 0)), TimeWindow.afternoon),
    );
    test(
      '16:59 is afternoon',
      () => expect(TimeWindow.of(at(16, 59)), TimeWindow.afternoon),
    );
    test(
      '17:00 is evening',
      () => expect(TimeWindow.of(at(17, 0)), TimeWindow.evening),
    );
    test(
      '20:59 is evening',
      () => expect(TimeWindow.of(at(20, 59)), TimeWindow.evening),
    );
    test(
      '21:00 is night',
      () => expect(TimeWindow.of(at(21, 0)), TimeWindow.night),
    );
    test(
      '00:00 is night',
      () => expect(TimeWindow.of(at(0, 0)), TimeWindow.night),
    );
    test('UTC input is converted to local', () {
      final local = at(12, 0);
      expect(TimeWindow.of(local.toUtc()), TimeWindow.afternoon);
    });
  });

  group('MapFilter', () {
    test('empty filter matches everything', () {
      final f = MapFilter();
      expect(f.isEmpty, isTrue);
      expect(f.isActive, isFalse);
      expect(f.matches(120, at(3, 0), null), isTrue);
      expect(f.matches(0, at(13, 0), 'cafe'), isTrue);
      expect(f.matchesReading(99, at(23, 0)), isTrue);
    });

    test('maxDb 50 includes 50.0 and excludes 50.1', () {
      final f = MapFilter(maxDb: 50);
      expect(f.matchesReading(50.0, at(12, 0)), isTrue);
      expect(f.matchesReading(50.1, at(12, 0)), isFalse);
      expect(f.matches(50.1, at(12, 0), null), isFalse);
    });

    test('window filter restricts by local time', () {
      final f = MapFilter(windows: {TimeWindow.night});
      expect(f.matchesReading(40, at(4, 59)), isTrue);
      expect(f.matchesReading(40, at(5, 0)), isFalse);
      expect(f.matchesReading(40, at(21, 0)), isTrue);
    });

    test('multiple windows are a union', () {
      final f = MapFilter(windows: {TimeWindow.morning, TimeWindow.evening});
      expect(f.matchesReading(40, at(8, 0)), isTrue);
      expect(f.matchesReading(40, at(18, 0)), isTrue);
      expect(f.matchesReading(40, at(13, 0)), isFalse);
    });

    test('tags apply to spots only', () {
      final f = MapFilter(tags: {'cafe'});
      expect(f.matchesReading(40, at(8, 0)), isTrue);
      expect(f.matches(40, at(8, 0), 'cafe'), isTrue);
      expect(f.matches(40, at(8, 0), 'park'), isFalse);
      expect(f.matches(40, at(8, 0), null), isFalse);
    });

    test('all criteria combine with AND', () {
      final f = MapFilter(
        maxDb: 60,
        windows: {TimeWindow.morning},
        tags: {'cafe'},
      );
      expect(f.matches(60, at(9, 0), 'cafe'), isTrue);
      expect(f.matches(61, at(9, 0), 'cafe'), isFalse);
      expect(f.matches(60, at(13, 0), 'cafe'), isFalse);
      expect(f.matches(60, at(9, 0), 'park'), isFalse);
    });

    test('copyWith replaces and clears fields', () {
      final f = MapFilter(maxDb: 50, tags: {'a'});
      expect(f.copyWith(maxDb: 60).maxDb, 60);
      expect(f.copyWith().maxDb, 50);
      expect(f.copyWith(clearMaxDb: true).maxDb, isNull);
      expect(f.copyWith(windows: {TimeWindow.night}).tags, {'a'});
      expect(f.maxDb, 50);
    });

    test('value equality and hashCode', () {
      final a = MapFilter(
        maxDb: 50,
        windows: {TimeWindow.night, TimeWindow.morning},
        tags: {'a', 'b'},
      );
      final b = MapFilter(
        maxDb: 50,
        windows: {TimeWindow.morning, TimeWindow.night},
        tags: {'b', 'a'},
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == a.copyWith(maxDb: 51), isFalse);
      expect(MapFilter(), MapFilter());
    });

    test('sets are unmodifiable and detached from the input', () {
      final input = <String>{'a'};
      final f = MapFilter(tags: input);
      input.add('b');
      expect(f.tags, {'a'});
      expect(() => f.tags.add('c'), throwsUnsupportedError);
      expect(() => f.months.add(1), throwsUnsupportedError);
    });
  });

  group('time range', () {
    final night = TimeOfDayRange(startMinutes: 22 * 60, endMinutes: 3 * 60);

    test('22:00 to 03:00 crosses midnight with an exclusive end', () {
      final f = MapFilter(timeRange: night);
      expect(f.isActive, isTrue);
      expect(f.matchesReading(40, at(23, 30)), isTrue);
      expect(f.matchesReading(40, at(2, 59)), isTrue);
      expect(f.matchesReading(40, at(22, 0)), isTrue);
      expect(f.matchesReading(40, at(3, 0)), isFalse);
      expect(f.matchesReading(40, at(21, 59)), isFalse);
      expect(f.matches(40, at(12, 0), null), isFalse);
    });

    test('a range within one day', () {
      final f = MapFilter(
        timeRange: TimeOfDayRange(startMinutes: 9 * 60, endMinutes: 17 * 60),
      );
      expect(f.matchesReading(40, at(9, 0)), isTrue);
      expect(f.matchesReading(40, at(16, 59)), isTrue);
      expect(f.matchesReading(40, at(17, 0)), isFalse);
      expect(f.matchesReading(40, at(8, 59)), isFalse);
    });

    test('start == end matches the whole day', () {
      final range = TimeOfDayRange(startMinutes: 600, endMinutes: 600);
      final f = MapFilter(timeRange: range);
      expect(range.isAllDay, isTrue);
      for (var h = 0; h < 24; h++) {
        expect(f.matchesReading(40, at(h, 0)), isTrue);
        expect(f.matchesReading(40, at(h, 59)), isTrue);
      }
    });

    test('uses the local time of UTC timestamps', () {
      final f = MapFilter(timeRange: night);
      expect(f.matchesReading(40, at(23, 30).toUtc()), isTrue);
      expect(f.matchesReading(40, at(12, 0).toUtc()), isFalse);
    });

    test('minutes outside 0..1439 are rejected', () {
      expect(
        () => TimeOfDayRange(startMinutes: -1, endMinutes: 0),
        throwsRangeError,
      );
      expect(
        () => TimeOfDayRange(startMinutes: 0, endMinutes: 1440),
        throwsRangeError,
      );
    });

    test('time range and windows are mutually exclusive', () {
      expect(
        () => MapFilter(windows: {TimeWindow.night}, timeRange: night),
        throwsArgumentError,
      );
      final withWindows = MapFilter(windows: {TimeWindow.night});
      final withRange = withWindows.copyWith(timeRange: night);
      expect(withRange.windows, isEmpty);
      expect(withRange.timeRange, night);

      final back = withRange.copyWith(windows: {TimeWindow.morning});
      expect(back.timeRange, isNull);
      expect(back.windows, {TimeWindow.morning});

      expect(withRange.copyWith(windows: const {}).timeRange, night);
      expect(withRange.copyWith(clearTimeRange: true).timeRange, isNull);
    });
  });

  group('date range', () {
    test('both end days are inclusive in local time', () {
      final f = MapFilter(
        fromDate: DateTime(2024, 12, 1, 15),
        toDate: DateTime(2024, 12, 31, 8),
      );
      expect(f.fromDate, DateTime(2024, 12, 1));
      expect(f.toDate, DateTime(2024, 12, 31));
      expect(f.dateRangeStart, DateTime(2024, 12, 1));
      expect(f.dateRangeEnd, DateTime(2025, 1, 1));
      expect(f.matchesReading(40, DateTime(2024, 12, 1)), isTrue);
      expect(f.matchesReading(40, DateTime(2024, 12, 31, 23, 59, 59)), isTrue);
      expect(f.matchesReading(40, DateTime(2024, 11, 30, 23, 59, 59)), isFalse);
      expect(f.matchesReading(40, DateTime(2025, 1, 1)), isFalse);
      expect(
        f.matchesReading(40, DateTime(2024, 12, 31, 23, 30).toUtc()),
        isTrue,
      );
    });

    test('a single day range', () {
      final day = DateTime(2024, 5, 10);
      final f = MapFilter(fromDate: day, toDate: day);
      expect(f.matchesReading(40, at(0, 0)), isTrue);
      expect(f.matchesReading(40, at(23, 59)), isTrue);
      expect(f.matchesReading(40, DateTime(2024, 5, 11)), isFalse);
      expect(f.matchesReading(40, DateTime(2024, 5, 9, 23, 59)), isFalse);
    });

    test('open-ended ranges', () {
      final from = MapFilter(fromDate: DateTime(2024, 5, 10));
      expect(from.dateRangeEnd, isNull);
      expect(from.matchesReading(40, DateTime(2030, 1, 1)), isTrue);
      expect(from.matchesReading(40, DateTime(2024, 5, 9, 23, 59)), isFalse);

      final to = MapFilter(toDate: DateTime(2024, 5, 10));
      expect(to.dateRangeStart, isNull);
      expect(to.matchesReading(40, DateTime(2000, 1, 1)), isTrue);
      expect(to.matchesReading(40, DateTime(2024, 5, 10, 23, 59)), isTrue);
      expect(to.matchesReading(40, DateTime(2024, 5, 11)), isFalse);
    });

    test('reversed bounds are swapped', () {
      final f = MapFilter(
        fromDate: DateTime(2024, 6, 1),
        toDate: DateTime(2024, 5, 1),
      );
      expect(f.fromDate, DateTime(2024, 5, 1));
      expect(f.toDate, DateTime(2024, 6, 1));
    });

    test('copyWith clears each bound', () {
      final f = MapFilter(
        fromDate: DateTime(2024, 5, 1),
        toDate: DateTime(2024, 6, 1),
      );
      expect(f.copyWith(clearFromDate: true).fromDate, isNull);
      expect(f.copyWith(clearFromDate: true).toDate, DateTime(2024, 6, 1));
      expect(f.copyWith(clearToDate: true).toDate, isNull);
      expect(f.copyWith().fromDate, DateTime(2024, 5, 1));
    });
  });

  group('months and day kind', () {
    test('December weekends match a December Saturday of any year only', () {
      final f = MapFilter(months: {12}, dayKind: DayKind.weekends);
      // Saturdays in December.
      expect(f.matchesReading(40, DateTime(2024, 12, 7, 23)), isTrue);
      expect(f.matchesReading(40, DateTime(2019, 12, 28, 2)), isTrue);
      expect(f.matchesReading(40, DateTime(2030, 12, 7, 12)), isTrue);
      // December weekday (Friday) and a November Saturday.
      expect(f.matchesReading(40, DateTime(2024, 12, 6, 23)), isFalse);
      expect(f.matchesReading(40, DateTime(2024, 11, 30, 23)), isFalse);
    });

    test('weekdays exclude Saturday and Sunday', () {
      final f = MapFilter(dayKind: DayKind.weekdays);
      expect(f.matchesReading(40, DateTime(2024, 12, 2)), isTrue); // Monday
      expect(f.matchesReading(40, DateTime(2024, 12, 6)), isTrue); // Friday
      expect(f.matchesReading(40, DateTime(2024, 12, 7)), isFalse); // Saturday
      expect(f.matchesReading(40, DateTime(2024, 12, 8)), isFalse); // Sunday
    });

    test('several months are a union', () {
      final f = MapFilter(months: {1, 7});
      expect(f.matchesReading(40, DateTime(2024, 1, 15)), isTrue);
      expect(f.matchesReading(40, DateTime(2024, 7, 15)), isTrue);
      expect(f.matchesReading(40, DateTime(2024, 6, 15)), isFalse);
    });

    test('months outside 1..12 are rejected', () {
      expect(() => MapFilter(months: {0}), throwsRangeError);
      expect(() => MapFilter(months: {13}), throwsRangeError);
    });

    test('copyWith replaces and clears day kind', () {
      final f = MapFilter(months: {12}, dayKind: DayKind.weekends);
      expect(f.copyWith(clearDayKind: true).dayKind, isNull);
      expect(f.copyWith(dayKind: DayKind.weekdays).dayKind, DayKind.weekdays);
      expect(f.copyWith(months: const {}).months, isEmpty);
      expect(f.copyWith().months, {12});
    });
  });

  group('new fields', () {
    test('count towards isEmpty', () {
      expect(MapFilter(fromDate: DateTime(2024)).isEmpty, isFalse);
      expect(MapFilter(toDate: DateTime(2024)).isEmpty, isFalse);
      expect(MapFilter(months: {1}).isEmpty, isFalse);
      expect(MapFilter(dayKind: DayKind.weekdays).isEmpty, isFalse);
      expect(
        MapFilter(timeRange: TimeOfDayRange(startMinutes: 0, endMinutes: 60))
            .isEmpty,
        isFalse,
      );
    });

    test('take part in value equality', () {
      MapFilter make() => MapFilter(
        timeRange: TimeOfDayRange(startMinutes: 1320, endMinutes: 180),
        fromDate: DateTime(2024, 12, 1, 10),
        toDate: DateTime(2024, 12, 31),
        months: {12, 1},
        dayKind: DayKind.weekends,
      );
      expect(make(), make());
      expect(make().hashCode, make().hashCode);
      expect(make() == make().copyWith(months: {12}), isFalse);
      expect(make() == make().copyWith(clearDayKind: true), isFalse);
      expect(make() == make().copyWith(clearTimeRange: true), isFalse);
      expect(make() == make().copyWith(clearToDate: true), isFalse);
    });

    test('all criteria combine with AND', () {
      final f = MapFilter(
        maxDb: 50,
        timeRange: TimeOfDayRange(startMinutes: 1320, endMinutes: 180),
        months: {12},
        dayKind: DayKind.weekends,
        fromDate: DateTime(2024, 1, 1),
      );
      expect(f.matchesReading(45, DateTime(2024, 12, 7, 23)), isTrue);
      expect(f.matchesReading(55, DateTime(2024, 12, 7, 23)), isFalse);
      expect(f.matchesReading(45, DateTime(2024, 12, 7, 12)), isFalse);
      expect(f.matchesReading(45, DateTime(2023, 12, 9, 23)), isFalse);
    });
  });
  group('MapFilterNotifier', () {
    late ProviderContainer container;
    setUp(() => container = ProviderContainer());
    tearDown(() => container.dispose());

    MapFilter state() => container.read(mapFilterProvider);
    MapFilterNotifier notifier() => container.read(mapFilterProvider.notifier);
    final range = TimeOfDayRange(startMinutes: 1320, endMinutes: 180);

    test('setting a time range clears window chips and vice versa', () {
      notifier().toggleWindow(TimeWindow.night);
      notifier().setTimeRange(range);
      expect(state().timeRange, range);
      expect(state().windows, isEmpty);

      notifier().toggleWindow(TimeWindow.morning);
      expect(state().windows, {TimeWindow.morning});
      expect(state().timeRange, isNull);

      notifier().setTimeRange(range);
      notifier().clearTimeRange();
      expect(state().timeRange, isNull);
      expect(state().windows, isEmpty);
    });

    test('setDateRange sets and clears each side', () {
      notifier().setDateRange(DateTime(2024, 12, 1), DateTime(2024, 12, 31));
      expect(state().fromDate, DateTime(2024, 12, 1));
      expect(state().toDate, DateTime(2024, 12, 31));
      notifier().setDateRange(null, DateTime(2024, 12, 31));
      expect(state().fromDate, isNull);
      expect(state().toDate, DateTime(2024, 12, 31));
      notifier().setDateRange(null, null);
      expect(state().fromDate, isNull);
      expect(state().toDate, isNull);
    });

    test('toggleMonth adds and removes', () {
      notifier().toggleMonth(12);
      notifier().toggleMonth(1);
      expect(state().months, {12, 1});
      notifier().toggleMonth(12);
      expect(state().months, {1});
      expect(() => notifier().toggleMonth(13), throwsRangeError);
    });

    test('setDayKind sets and clears', () {
      notifier().setDayKind(DayKind.weekends);
      expect(state().dayKind, DayKind.weekends);
      notifier().setDayKind(null);
      expect(state().dayKind, isNull);
    });

    test('reset clears every filter', () {
      notifier()
        ..setMaxDb(60)
        ..toggleTag('cafe')
        ..setTimeRange(range)
        ..setDateRange(DateTime(2024), DateTime(2025))
        ..toggleMonth(12)
        ..setDayKind(DayKind.weekdays);
      expect(state().isActive, isTrue);
      notifier().reset();
      expect(state(), MapFilter());
      expect(state().isEmpty, isTrue);
    });
  });
}
