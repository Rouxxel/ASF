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

/// Locates the user for the map marker and the "center on me" button.
class MapLocationNotifier extends Notifier<MapLocationState> {
  @override
  MapLocationState build() => const MapLocationState();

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
