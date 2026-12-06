import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// RMS user acceleration in m/s^2 below which the device counts as still.
const double kStillThresholdMps2 = 0.15;

/// Window over which the RMS acceleration is measured.
const Duration kStillWindow = Duration(seconds: 2);

/// Reports whether the device is lying still.
abstract class MotionService {
  /// Emits true when the device becomes still and false when it moves.
  /// Each listener gets its own sensor subscription; nothing is emitted
  /// until the first full window, so treat "no value yet" as moving.
  Stream<bool> get still;
}

/// Decides stillness from user-acceleration samples (gravity removed): still
/// when the RMS magnitude over the last [window] is below [thresholdMps2].
/// Not still until the samples span a full window.
class StillnessDetector {
  StillnessDetector({
    this.thresholdMps2 = kStillThresholdMps2,
    this.window = kStillWindow,
  });

  final double thresholdMps2;
  final Duration window;

  final Queue<(DateTime, double)> _samples = Queue();
  double _sumSquares = 0;
  DateTime? _firstTime;

  /// Adds a sample taken at [time] and returns whether the device is still.
  bool add(double x, double y, double z, DateTime time) {
    final squared = x * x + y * y + z * z;
    if (!squared.isFinite) return false;
    final first = _firstTime ??= time;
    _samples.addLast((time, squared));
    _sumSquares += squared;
    final cutoff = time.subtract(window);
    while (_samples.first.$1.isBefore(cutoff)) {
      _sumSquares -= _samples.removeFirst().$2;
    }
    if (time.difference(first) < window) return false;
    final rms = math.sqrt(math.max(0.0, _sumSquares) / _samples.length);
    return rms < thresholdMps2;
  }

  /// Drops all samples.
  void reset() {
    _samples.clear();
    _sumSquares = 0;
    _firstTime = null;
  }
}

/// [MotionService] backed by the `sensors_plus` user accelerometer.
class SensorsMotionService implements MotionService {
  SensorsMotionService({
    Stream<UserAccelerometerEvent> Function()? accelerometer,
    this.thresholdMps2 = kStillThresholdMps2,
    this.window = kStillWindow,
  }) : _accelerometer = accelerometer ?? userAccelerometerEventStream;

  final Stream<UserAccelerometerEvent> Function() _accelerometer;
  final double thresholdMps2;
  final Duration window;

  @override
  Stream<bool> get still async* {
    final detector = StillnessDetector(
      thresholdMps2: thresholdMps2,
      window: window,
    );
    bool? last;
    try {
      await for (final e in _accelerometer()) {
        final now = detector.add(e.x, e.y, e.z, e.timestamp);
        if (now != last) {
          last = now;
          yield now;
        }
      }
    } catch (_) {
      // No accelerometer: report moving so no fix is ever pinned.
      if (last != false) yield false;
    }
  }
}

/// Controllable [MotionService] for tests.
class FakeMotionService implements MotionService {
  FakeMotionService([this._value]);

  final StreamController<bool> _controller = StreamController.broadcast();
  bool? _value;

  /// The last value set, or null when none was set.
  bool? get value => _value;

  /// Emits [still] to every listener; later listeners start with it.
  void setStill(bool still) {
    _value = still;
    _controller.add(still);
  }

  @override
  Stream<bool> get still async* {
    final current = _value;
    if (current != null) yield current;
    yield* _controller.stream;
  }

  Future<void> close() => _controller.close();
}

/// Device stillness. Override with [FakeMotionService] in tests.
final motionServiceProvider = Provider<MotionService>(
  (ref) => SensorsMotionService(),
);
