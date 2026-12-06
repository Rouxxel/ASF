import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/services/app_paths.dart';
import '../../sensing/data/location_providers.dart';
import '../../sensing/data/location_service.dart';
import '../data/tile_cache.dart';

/// OpenStreetMap raster tile URL template.
const String osmTileUrlTemplate =
    'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

/// Package name sent in the tile request User-Agent.
const String mapUserAgentPackageName = 'com.rouxxel.asf';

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
  const MapLocationState({this.position, this.failure});

  final LatLng? position;
  final LocationFailure? failure;
}

/// Locates the user for the map marker and the "center on me" button, and
/// keeps the marker on the live position stream while the map tracks.
class MapLocationNotifier extends Notifier<MapLocationState> {
  StreamSubscription<LocationFix>? _subscription;
  bool _tracking = false;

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
      );
      return;
    }
    _subscription = stream.listen(
      _onFix,
      onError: _onError,
      onDone: stopTracking,
    );
  }

  /// Stops the live stream. The cancel is issued now but not awaited, so a
  /// platform that is slow to confirm cannot block the caller.
  void stopTracking() {
    _generation++;
    _tracking = false;
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) {
      unawaited(subscription.cancel().catchError((Object _) {}));
    }
  }

  void _onFix(LocationFix fix) =>
      state = MapLocationState(position: LatLng(fix.latitude, fix.longitude));

  void _onError(Object error) {
    stopTracking();
    state = MapLocationState(
      position: state.position,
      failure: locationFailureOf(error),
    );
  }

  /// Requests one position and stores the result. Returns the new state.
  Future<MapLocationState> locate() async {
    final result = await ref.read(locationServiceProvider).currentPosition();
    final fix = result.fix;
    final next = fix == null
        ? MapLocationState(position: state.position, failure: result.failure)
        : MapLocationState(position: LatLng(fix.latitude, fix.longitude));
    if (ref.mounted) state = next;
    return next;
  }
}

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
