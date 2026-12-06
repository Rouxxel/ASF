import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// Reads the direction the device is facing.
abstract class HeadingService {
  /// Current heading in degrees, 0 (north) up to but excluding 360, or null
  /// when no compass reading is available.
  Future<double?> currentHeading();
}

/// Converts a magnetometer reading (device frame, microtesla) to a heading in
/// degrees 0..360. Assumes the device is held roughly flat; tilt is not
/// compensated. Returns null for a zero or non-finite field.
double? headingFromMagnetometer(double x, double y) {
  if (!x.isFinite || !y.isFinite || (x == 0 && y == 0)) return null;
  final degrees = math.atan2(-x, y) * 180 / math.pi;
  final normalized = degrees % 360;
  return normalized >= 360 ? 0 : normalized;
}

/// [HeadingService] backed by the `sensors_plus` magnetometer.
class SensorsHeadingService implements HeadingService {
  SensorsHeadingService({
    Stream<MagnetometerEvent> Function()? magnetometer,
    this.timeout = const Duration(seconds: 2),
  }) : _magnetometer = magnetometer ?? magnetometerEventStream;

  final Stream<MagnetometerEvent> Function() _magnetometer;

  /// How long to wait for the first sensor event.
  final Duration timeout;

  @override
  Future<double?> currentHeading() async {
    try {
      final event = await _magnetometer().first.timeout(timeout);
      return headingFromMagnetometer(event.x, event.y);
    } catch (_) {
      return null;
    }
  }
}

/// Fixed-value [HeadingService] for tests.
class FakeHeadingService implements HeadingService {
  FakeHeadingService([this.heading]);

  double? heading;

  @override
  Future<double?> currentHeading() async => heading;
}

final headingServiceProvider = Provider<HeadingService>(
  (ref) => SensorsHeadingService(),
);
