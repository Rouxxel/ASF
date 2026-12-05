import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/sensing/domain/rolling_db_window.dart';

void main() {
  final t0 = DateTime.utc(2025, 1, 1, 12);
  DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

  test('constant 60 dB gives Leq 60, min 60, max 60', () {
    final w = RollingDbWindow();
    for (var i = 0; i < 10; i++) {
      w.add(at(i * 100), 60);
    }
    final s = w.stats()!;
    expect(s.leq, closeTo(60.0, 0.01));
    expect(s.min, 60);
    expect(s.max, 60);
  });

  test('samples 50 and 70 give Leq about 67', () {
    final w = RollingDbWindow()
      ..add(at(0), 50)
      ..add(at(100), 70);
    final s = w.stats()!;
    expect(s.leq, closeTo(67.0, 0.1));
    expect(s.min, 50);
    expect(s.max, 70);
  });

  test('samples older than the window are excluded', () {
    final w = RollingDbWindow()
      ..add(at(0), 90)
      ..add(at(1000), 50)
      ..add(at(4500), 60);
    final s = w.stats()!;
    expect(w.length, 2);
    expect(s.max, 60);
    expect(s.min, 50);
  });

  test('sample exactly one window old is evicted', () {
    final w = RollingDbWindow()
      ..add(at(0), 90)
      ..add(at(4000), 60);
    expect(w.length, 1);
    expect(w.stats()!.max, 60);
  });

  test('empty window returns null', () {
    final w = RollingDbWindow();
    expect(w.stats(), isNull);
    expect(w.stats(now: at(0)), isNull);
  });

  test('stats(now) evicts aged-out samples and can empty the window', () {
    final w = RollingDbWindow()..add(at(0), 60);
    expect(w.stats(now: at(3999)), isNotNull);
    expect(w.stats(now: at(5000)), isNull);
  });

  test('custom window is honoured', () {
    final w = RollingDbWindow(window: const Duration(seconds: 3))
      ..add(at(0), 80)
      ..add(at(3500), 40);
    expect(w.stats()!.max, 40);
  });

  test('window outside 3 to 5 seconds is rejected', () {
    expect(
      () => RollingDbWindow(window: const Duration(seconds: 2)),
      throwsArgumentError,
    );
    expect(
      () => RollingDbWindow(window: const Duration(seconds: 6)),
      throwsArgumentError,
    );
    expect(
      () => RollingDbWindow(window: const Duration(seconds: 5)),
      returnsNormally,
    );
  });

  test('NaN, infinite and out-of-order samples are ignored', () {
    final w = RollingDbWindow()
      ..add(at(1000), 60)
      ..add(at(1100), double.nan)
      ..add(at(1200), double.infinity)
      ..add(at(500), 99);
    expect(w.length, 1);
  });

  test('clear empties the window', () {
    final w = RollingDbWindow()..add(at(0), 60);
    w.clear();
    expect(w.stats(), isNull);
  });
}
