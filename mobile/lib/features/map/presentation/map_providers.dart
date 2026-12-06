import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/services/app_paths.dart';
import '../../sensing/data/location_providers.dart';
import '../../sensing/data/location_service.dart';
import '../../sensing/data/motion_service.dart';
import '../../sensing/domain/fix_filter.dart';
import '../../sensing/domain/position_smoother.dart';
import '../../walk/domain/path_distance.dart';
import '../data/tile_cache.dart';

/// OpenStreetMap raster tile URL template.
const String osmTileUrlTemplate =
    'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

/// Package name sent in the tile request User-Agent.
const String mapUserAgentPackageName = 'com.rouxxel.asf';

/// Speed limit of the live marker's speed gate in m/s: the vehicle limit, so
/// the marker still follows a train.
const double kMarkerMaxSpeedMps = kVehicleMaxSpeedMps;

/// Accuracy radius in meters above which the marker shows its accuracy as a
/// faint ring.
const double kMarkerAccuracyRingMinM = 20.0;

/// While the receiver reports a Doppler speed, a fix is also rejected when it
/// implies more than this many times that speed (and more than
/// [kWalkingMaxSpeedMps]), after allowing for both accuracy radii. A one-fix
/// jump of 50 m on a phone lying on a table implies 50 m/s, under the vehicle
/// limit, but its Doppler speed stays near zero.
const double kMarkerDopplerSpeedFactor = 2.0;

/// After this many fixes in a row rejected by the Doppler check, the next fix
/// is judged by the speed gate alone, so a wrong reference cannot freeze the
/// marker.
const int kMarkerMaxDopplerRejections = 3;

/// Tile provider used by the base map: disk-cached once the app paths are
/// known, plain network until then. Override in tests to avoid network access.
final tileProviderProvider = Provider<TileProvider>((ref) {
  final paths = ref.watch(appPathsProvider).value;
  return paths == null
      ? NetworkTileProvider()
      : createCachedTileProvider(paths);
});

/// Latest result of locating the user: a [position] or a [failure].
class MapLocationState {
  const MapLocationState({this.position, this.failure, this.accuracyMeters});

  final LatLng? position;
  final LocationFailure? failure;

  /// Accuracy radius in meters of the fix behind [position], when known.
  final double? accuracyMeters;

  /// Whether the marker should show its accuracy ring
  /// (accuracy worse than [kMarkerAccuracyRingMinM]).
  bool get showsAccuracyRing {
    final accuracy = accuracyMeters;
    return position != null &&
        accuracy != null &&
        accuracy.isFinite &&
        accuracy > kMarkerAccuracyRingMinM;
  }
}

/// Locates the user for the map marker and the "center on me" button, and
/// keeps the marker on the live position stream while the map tracks.
///
/// Live fixes pass the speed gate (at [kMarkerMaxSpeedMps], plus a Doppler
/// check, see [kMarkerDopplerSpeedFactor]), the stationary filter (fed by
/// [motionServiceProvider]) and the [PositionSmoother] before they move the
/// marker. Display only: readings keep their raw positions.
class MapLocationNotifier extends Notifier<MapLocationState> {
  StreamSubscription<LocationFix>? _subscription;
  StreamSubscription<bool>? _motionSubscription;
  bool _tracking = false;

  /// Device stillness; false (moving) until the motion service reports.
  bool _still = false;
  int _dopplerRejections = 0;
  final FixFilter _filter = FixFilter(maxSpeedMps: kMarkerMaxSpeedMps);
  final PositionSmoother _smoother = PositionSmoother();

  /// Bumped on every start and stop, so a start that finishes after a stop
  /// does not subscribe.
  int _generation = 0;

  @override
  MapLocationState build() {
    ref.onDispose(stopTracking);
    return const MapLocationState();
  }

  /// Whether the live stream is starting or running.
  bool get isTracking => _tracking;

  /// Starts moving the marker with each live fix. Does nothing while already
  /// tracking. A failure to start, or an error on the stream, is stored in
  /// the state and ends tracking. The stream has no foreground-service
  /// notification (see [screenLocationSourceProvider]).
  Future<void> startTracking() async {
    if (_tracking) return;
    _tracking = true;
    final generation = ++_generation;
    final result = await ref.read(screenLocationServiceProvider).positions();
    if (!ref.mounted || generation != _generation) return;
    final stream = result.stream;
    if (stream == null) {
      _tracking = false;
      state = MapLocationState(
        position: state.position,
        failure: result.failure,
        accuracyMeters: state.accuracyMeters,
      );
      return;
    }
    _motionSubscription = ref
        .read(motionServiceProvider)
        .still
        .listen((still) => _still = still, onError: (Object _) {});
    _subscription = stream.listen(
      _onFix,
      onError: _onError,
      onDone: stopTracking,
    );
  }

  /// Stops the live stream and resets the filters. The cancels are issued
  /// now but not awaited, so a platform that is slow to confirm cannot block
  /// the caller.
  void stopTracking() {
    _generation++;
    _tracking = false;
    _resetFilters();
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) {
      unawaited(subscription.cancel().catchError((Object _) {}));
    }
    final motion = _motionSubscription;
    _motionSubscription = null;
    _still = false;
    if (motion != null) {
      unawaited(motion.cancel().catchError((Object _) {}));
    }
  }

  void _resetFilters() {
    _filter.reset();
    _smoother.reset();
    _dopplerRejections = 0;
  }

  void _onFix(LocationFix raw) {
    if (_rejectedByDoppler(raw)) return;
    final filtered = _filter.process(raw, still: _still).fix;
    if (filtered == null) return;
    final shown = _smoother.smooth(filtered);
    state = MapLocationState(
      position: LatLng(shown.latitude, shown.longitude),
      accuracyMeters: shown.accuracyMeters,
    );
  }

  /// Whether [fix] implies more than [kMarkerDopplerSpeedFactor] times its
  /// Doppler speed (and more than [kWalkingMaxSpeedMps]) from the speed
  /// gate's reference. Never rejects more than [kMarkerMaxDopplerRejections]
  /// fixes in a row.
  bool _rejectedByDoppler(LocationFix fix) {
    final reference = _filter.gate.reference;
    final doppler = fix.dopplerSpeedMps;
    if (reference == null || doppler == null || !doppler.isFinite) {
      return false;
    }
    final limit = math.max(
      kWalkingMaxSpeedMps,
      doppler * kMarkerDopplerSpeedFactor,
    );
    if (limit >= kMarkerMaxSpeedMps) return false;
    final distance = haversineDistanceM(
      (lat: reference.latitude, lng: reference.longitude),
      (lat: fix.latitude, lng: fix.longitude),
    );
    final dtS = math.max(
      0.0,
      fix.timestamp.difference(reference.timestamp).inMicroseconds / 1e6,
    );
    final slack = _radiusM(reference) + _radiusM(fix);
    final rejected =
        distance - slack > limit * dtS &&
        _dopplerRejections < kMarkerMaxDopplerRejections;
    _dopplerRejections = rejected ? _dopplerRejections + 1 : 0;
    return rejected;
  }

  void _onError(Object error) {
    stopTracking();
    state = MapLocationState(
      position: state.position,
      failure: locationFailureOf(error),
      accuracyMeters: state.accuracyMeters,
    );
  }

  /// Requests one position and stores the result. Returns the new state.
  /// A fix is shown as it is and reseeds the live filters.
  Future<MapLocationState> locate() async {
    final result = await ref.read(locationServiceProvider).currentPosition();
    final fix = result.fix;
    final next = fix == null
        ? MapLocationState(
            position: state.position,
            failure: result.failure,
            accuracyMeters: state.accuracyMeters,
          )
        : MapLocationState(
            position: LatLng(fix.latitude, fix.longitude),
            accuracyMeters: fix.accuracyMeters,
          );
    if (!ref.mounted) return next;
    if (fix != null) {
      _resetFilters();
      _filter.process(fix, still: _still);
      _smoother.smooth(fix);
    }
    state = next;
    return next;
  }
}

/// Accuracy radius in meters; unusable values count as zero.
double _radiusM(LocationFix fix) =>
    fix.accuracyMeters.isFinite && fix.accuracyMeters > 0
    ? fix.accuracyMeters
    : 0.0;

final mapLocationProvider =
    NotifierProvider<MapLocationNotifier, MapLocationState>(
      MapLocationNotifier.new,
    );

/// Tile provider that returns a blank tile without any network access.
class BlankTileProvider extends TileProvider {
  static final Uint8List _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  );

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(_png);
}
