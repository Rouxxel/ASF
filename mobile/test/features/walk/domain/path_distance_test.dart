import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/walk/domain/path_distance.dart';

void main() {
  test('one degree of longitude at the equator is about 111195 m', () {
    final d = haversineDistanceM((lat: 0, lng: 0), (lat: 0, lng: 1));
    expect((d - 111195).abs() / 111195, lessThan(0.005));
  });

  test('identical points are 0 m apart', () {
    expect(haversineDistanceM((lat: 10, lng: 20), (lat: 10, lng: 20)), 0);
  });

  test('path with fewer than 2 points has distance 0', () {
    expect(pathDistanceM(const []), 0);
    expect(pathDistanceM([(lat: 1, lng: 1)]), 0);
  });

  test('path distance sums consecutive segments', () {
    const a = (lat: 0.0, lng: 0.0);
    const b = (lat: 0.0, lng: 1.0);
    const c = (lat: 1.0, lng: 1.0);
    expect(
      pathDistanceM([a, b, c]),
      closeTo(haversineDistanceM(a, b) + haversineDistanceM(b, c), 1e-6),
    );
  });
}
