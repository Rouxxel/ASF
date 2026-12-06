import 'dart:math' as math;

import '../../walk/domain/path_distance.dart';
import '../data/location_service.dart';

/// Acceleration noise in m/s^2 of the smoother's constant-velocity model,
/// sized for a person changing pace and turning while walking. Lower values
/// smooth more but overshoot corners: at 0.3 a right-angle turn at 1.4 m/s
/// with 10 m accuracy overshoots the path by about 3 m.
const double kSmootherAccelerationNoiseMps2 = 0.3;

/// Initial velocity standard deviation in m/s after a reset (brisk walk).
const double kSmootherInitialSpeedSigmaMps = 2.0;

/// Floor for the measurement accuracy in meters, so a fix reporting zero or
/// an invalid accuracy cannot pin the estimate.
const double kSmootherMinAccuracyM = 1.0;

/// A gap between fixes longer than this restarts the smoother at the new fix.
const Duration kSmootherResetGap = Duration(seconds: 10);

/// Smooths a stream of fixes for display with an accuracy-weighted Kalman
/// filter. Each axis (east and north, in meters on a local plane around the
/// first fix) has its own position/velocity filter; a fix's accuracy radius
/// is its measurement standard deviation.
///
/// Display only: readings keep their raw positions.
class PositionSmoother {
  PositionSmoother({
    this.accelerationNoiseMps2 = kSmootherAccelerationNoiseMps2,
    this.resetGap = kSmootherResetGap,
  }) : assert(accelerationNoiseMps2 > 0);

  final double accelerationNoiseMps2;
  final Duration resetGap;

  double _originLat = 0;
  double _originLng = 0;
  double _metersPerDegLng = 0;
  DateTime? _lastTime;
  final _AxisFilter _east = _AxisFilter();
  final _AxisFilter _north = _AxisFilter();

  /// Returns [fix] with its position replaced by the smoothed estimate.
  /// Accuracy, timestamp and speed stay those of [fix].
  LocationFix smooth(LocationFix fix) {
    final last = _lastTime;
    final variance = math
        .pow(
          math.max(
            fix.accuracyMeters.isFinite ? fix.accuracyMeters : 0.0,
            kSmootherMinAccuracyM,
          ),
          2,
        )
        .toDouble();
    final gap = last == null ? null : fix.timestamp.difference(last);
    if (gap == null || gap > resetGap) {
      _restart(fix, variance);
      return fix;
    }
    final dtS = math.max(0.0, gap.inMicroseconds / 1e6);
    final q = accelerationNoiseMps2 * accelerationNoiseMps2;
    final (x, y) = _toLocal(fix);
    _east
      ..predict(dtS, q)
      ..update(x, variance);
    _north
      ..predict(dtS, q)
      ..update(y, variance);
    if (!fix.timestamp.isBefore(last!)) _lastTime = fix.timestamp;
    return LocationFix(
      latitude: _originLat + _north.position / _metersPerDegLat,
      longitude: _originLng + _east.position / _metersPerDegLng,
      accuracyMeters: fix.accuracyMeters,
      timestamp: fix.timestamp,
      speedMps: fix.speedMps,
      speedAccuracyMps: fix.speedAccuracyMps,
    );
  }

  /// Forgets all state; the next fix is returned unchanged.
  void reset() => _lastTime = null;

  void _restart(LocationFix fix, double variance) {
    _originLat = fix.latitude;
    _originLng = fix.longitude;
    _metersPerDegLng =
        _metersPerDegLat *
        math.max(math.cos(fix.latitude * math.pi / 180), 1e-6);
    _lastTime = fix.timestamp;
    const speedVariance =
        kSmootherInitialSpeedSigmaMps * kSmootherInitialSpeedSigmaMps;
    _east.init(variance, speedVariance);
    _north.init(variance, speedVariance);
  }

  (double, double) _toLocal(LocationFix fix) => (
    (fix.longitude - _originLng) * _metersPerDegLng,
    (fix.latitude - _originLat) * _metersPerDegLat,
  );

  static const double _metersPerDegLat = earthRadiusM * math.pi / 180;
}

/// Constant-velocity Kalman filter on one axis: state (position, velocity),
/// covariance [[p00, p01], [p01, p11]].
class _AxisFilter {
  double position = 0;
  double velocity = 0;
  double _p00 = 0;
  double _p01 = 0;
  double _p11 = 0;

  void init(double positionVariance, double velocityVariance) {
    position = 0;
    velocity = 0;
    _p00 = positionVariance;
    _p01 = 0;
    _p11 = velocityVariance;
  }

  /// Advances [dtS] seconds with white acceleration noise of variance [q].
  void predict(double dtS, double q) {
    if (dtS <= 0) return;
    final dt2 = dtS * dtS;
    position += velocity * dtS;
    final p00 = _p00 + 2 * dtS * _p01 + dt2 * _p11 + q * dt2 * dt2 / 4;
    final p01 = _p01 + dtS * _p11 + q * dt2 * dtS / 2;
    final p11 = _p11 + q * dt2;
    _p00 = p00;
    _p01 = p01;
    _p11 = p11;
  }

  /// Folds in a position measurement [z] with variance [r].
  void update(double z, double r) {
    final s = _p00 + r;
    final k0 = _p00 / s;
    final k1 = _p01 / s;
    final innovation = z - position;
    position += k0 * innovation;
    velocity += k1 * innovation;
    final p00 = (1 - k0) * _p00;
    final p01 = (1 - k0) * _p01;
    final p11 = _p11 - k1 * _p01;
    _p00 = p00;
    _p01 = p01;
    _p11 = p11;
  }
}
