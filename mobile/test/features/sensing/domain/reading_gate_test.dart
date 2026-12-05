import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/sensing/domain/reading_gate.dart';

void main() {
  const gate = ReadingGate();

  test('accepts exactly 25.0 and below', () {
    expect(gate.accept(25.0), isTrue);
    expect(gate.accept(3.0), isTrue);
    expect(gate.accept(0), isTrue);
  });

  test('rejects above 25 m', () {
    expect(gate.accept(25.1), isFalse);
  });

  test('rejects null and NaN', () {
    expect(gate.accept(null), isFalse);
    expect(gate.accept(double.nan), isFalse);
  });

  test('threshold is configurable', () {
    const strict = ReadingGate(maxAccuracyM: 10);
    expect(strict.accept(10), isTrue);
    expect(strict.accept(10.5), isFalse);
  });
}
