import 'dart:math' as math;

import '../../walk/domain/path_distance.dart';
import '../data/location_service.dart';

/// Speed limit for walking and cycling in m/s (about 43 km/h). A fix that
/// implies more than this from the last accepted fix is a GPS jump.
const double kWalkingMaxSpeedMps = 12.0;

/// Speed limit for display-only position filtering in m/s (about 250 km/h),
/// high enough that a marker still follows a train.
const double kVehicleMaxSpeedMps = 70.0;

/// Minimum radius in meters around the stationary anchor inside which new
/// fixes are pinned to the anchor while the device is still.
const double kStationaryMinRadiusM = 15.0;

/// Consecutive rejected fixes that agree with each other before the speed
/// gate accepts the latest one as the new reference.
const int kGateRecoveryFixes = 3;

/// Gap since the last accepted fix after which the speed gate accepts the
/// next fix as the new reference.
const Duration kGateResetGap = Duration(seconds: 30);

/// Outcome of [SpeedGate.check] for one fix.
class SpeedGateResult {
  const SpeedGateResult({
    required this.accepted,
    this.impliedSpeedMps,
    this.dopplerSpeedMps,
  });

  /// Whether the fix passed the gate and became the new reference.
  final bool accepted;

  /// Straight-line distance from the previous accepted fix divided by the
  /// elapsed time, in m/s. For a fix accepted by recovery it is measured
  /// across the agreeing rejected fixes instead. Null for the first fix
  /// after a reset or when no time has passed.
  final double? impliedSpeedMps;

  /// The fix's receiver-measured speed ([LocationFix.dopplerSpeedMps]),
  /// reported as is and never used to reject the fix.
  final double? dopplerSpeedMps;

  /// Best available speed: Doppler when valid, otherwise [impliedSpeedMps].
  double? get speedMps => dopplerSpeedMps ?? impliedSpeedMps;
}

/// Rejects fixes that would require moving faster than [maxSpeedMps] from
/// the last accepted fix, after allowing for both accuracy radii:
/// a fix is rejected when `distance - acc1 - acc2 > maxSpeedMps * dt`.
///
/// A rejected fix never becomes the reference on its own, so both a spike
/// and the return to the true position are judged against the last good
/// fix. Two recovery rules keep a stale reference (after a vehicle ride or
/// a bad first fix) from rejecting every later fix:
///
/// - after [recoveryFixes] consecutive rejected fixes that pass the same
///   rule against each other (every pair), the latest is accepted;
/// - a fix more than [resetGap] after the last accepted fix is accepted.
class SpeedGate {
  SpeedGate({
    this.maxSpeedMps = kWalkingMaxSpeedMps,
    this.recoveryFixes = kGateRecoveryFixes,
    this.resetGap = kGateResetGap,
  }) : assert(maxSpeedMps > 0),
       assert(recoveryFixes >= 2);

  final double maxSpeedMps;
  final int recoveryFixes;
  final Duration resetGap;

  LocationFix? _reference;

  /// Consecutive rejected fixes, oldest first, at most [recoveryFixes].
  final List<LocationFix> _rejected = [];

  /// The last accepted fix, or null after [reset].
  LocationFix? get reference => _reference;

  /// Judges [fix]; an accepted fix becomes the new reference.
  SpeedGateResult check(LocationFix fix) {
    final reference = _reference;
    final doppler = fix.dopplerSpeedMps;
    if (reference == null) {
      _accept(fix);
      return SpeedGateResult(accepted: true, dopplerSpeedMps: doppler);
    }
    final dtS = _secondsBetween(reference, fix);
    final implied = dtS > 0 ? _distanceM(reference, fix) / dtS : null;
    if (_consistent(reference, fix) || dtS * 1e6 > resetGap.inMicroseconds) {
      _accept(fix);
      return SpeedGateResult(
        accepted: true,
        impliedSpeedMps: implied,
        dopplerSpeedMps: doppler,
      );
    }

    _rejected.add(fix);
    if (_rejected.length > recoveryFixes) _rejected.removeAt(0);
    if (_rejected.length == recoveryFixes && _rejectedAgree()) {
      final first = _rejected.first;
      final spanS = _secondsBetween(first, fix);
      _accept(fix);
      return SpeedGateResult(
        accepted: true,
        impliedSpeedMps: spanS > 0 ? _distanceM(first, fix) / spanS : null,
        dopplerSpeedMps: doppler,
      );
    }
    return SpeedGateResult(
      accepted: false,
      impliedSpeedMps: implied,
      dopplerSpeedMps: doppler,
    );
  }

  /// Forgets the reference; the next fix is accepted unconditionally.
  void reset() {
    _reference = null;
    _rejected.clear();
  }

  void _accept(LocationFix fix) {
    _reference = fix;
    _rejected.clear();
  }

  /// Whether going from [a] to [b] is possible within [maxSpeedMps].
  bool _consistent(LocationFix a, LocationFix b) =>
      _distanceM(a, b) - _radiusM(a) - _radiusM(b) <=
      maxSpeedMps * _secondsBetween(a, b);

  bool _rejectedAgree() {
    for (var i = 0; i < _rejected.length; i++) {
      for (var j = i + 1; j < _rejected.length; j++) {
        if (!_consistent(_rejected[i], _rejected[j])) return false;
      }
    }
    return true;
  }

  /// Seconds from [a] to [b], never negative.
  static double _secondsBetween(LocationFix a, LocationFix b) =>
      math.max(0.0, b.timestamp.difference(a.timestamp).inMicroseconds / 1e6);
}

/// Pins fixes to an anchor while the device is still, so GPS jitter on a
/// table does not show up as movement.
///
/// While still, a fix within `max(accuracy, minRadiusM)` of the anchor is
/// replaced by the anchor position; a larger move breaks the anchor and the
/// fix becomes the new anchor. When the device is moving the anchor is
/// dropped and fixes pass unchanged.
class StationaryFilter {
  StationaryFilter({this.minRadiusM = kStationaryMinRadiusM})
    : assert(minRadiusM >= 0);

  final double minRadiusM;

  LocationFix? _anchor;

  /// The current anchor, or null when moving or after [reset].
  LocationFix? get anchor => _anchor;

  /// Returns [fix], or the anchor position (with the fix's timestamp and
  /// speed) when [still] and the fix is within the anchor radius.
  LocationFix apply(LocationFix fix, {required bool still}) {
    final anchor = _anchor;
    if (!still) {
      _anchor = null;
      return fix;
    }
    if (anchor != null &&
        _distanceM(anchor, fix) <= math.max(_radiusM(fix), minRadiusM)) {
      return LocationFix(
        latitude: anchor.latitude,
        longitude: anchor.longitude,
        accuracyMeters: anchor.accuracyMeters,
        timestamp: fix.timestamp,
        speedMps: fix.speedMps,
        speedAccuracyMps: fix.speedAccuracyMps,
      );
    }
    _anchor = fix;
    return fix;
  }

  /// Drops the anchor.
  void reset() => _anchor = null;
}

/// Outcome of [FixFilter.process].
class FixFilterResult {
  const FixFilterResult({required this.gate, this.fix});

  /// The speed gate's verdict and speeds for the raw fix.
  final SpeedGateResult gate;

  /// The fix to use (possibly pinned to the stationary anchor), or null
  /// when the speed gate rejected it.
  final LocationFix? fix;

  bool get accepted => gate.accepted;
}

/// [SpeedGate] followed by [StationaryFilter].
class FixFilter {
  FixFilter({
    double maxSpeedMps = kWalkingMaxSpeedMps,
    double stationaryMinRadiusM = kStationaryMinRadiusM,
  }) : gate = SpeedGate(maxSpeedMps: maxSpeedMps),
       stationary = StationaryFilter(minRadiusM: stationaryMinRadiusM);

  final SpeedGate gate;
  final StationaryFilter stationary;

  /// Runs [fix] through the gate, then the stationary filter.
  FixFilterResult process(LocationFix fix, {required bool still}) {
    final verdict = gate.check(fix);
    if (!verdict.accepted) return FixFilterResult(gate: verdict);
    return FixFilterResult(
      gate: verdict,
      fix: stationary.apply(fix, still: still),
    );
  }

  /// Resets both stages.
  void reset() {
    gate.reset();
    stationary.reset();
  }
}

double _distanceM(LocationFix a, LocationFix b) => haversineDistanceM(
  (lat: a.latitude, lng: a.longitude),
  (lat: b.latitude, lng: b.longitude),
);

/// Accuracy radius in meters; unusable values count as zero.
double _radiusM(LocationFix fix) =>
    fix.accuracyMeters.isFinite && fix.accuracyMeters > 0
    ? fix.accuracyMeters
    : 0.0;
