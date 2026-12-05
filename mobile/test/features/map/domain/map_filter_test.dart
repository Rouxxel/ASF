import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/map/domain/map_filter.dart';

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
    });
  });
}
