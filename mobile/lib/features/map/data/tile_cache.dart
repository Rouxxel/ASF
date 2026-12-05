import 'package:dio_cache_interceptor_file_store/dio_cache_interceptor_file_store.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cache/flutter_map_cache.dart';
import 'package:path/path.dart' as p;

import '../../../core/services/app_paths.dart';

/// Directory name, under the app documents directory, holding cached tiles.
const String tileCacheDirName = 'tile_cache';

/// How long a cached tile stays usable.
const Duration tileCacheMaxStale = Duration(days: 30);

/// Absolute path of the tile cache directory for [paths].
String tileCacheDir(AppPaths paths) => p.join(paths.root, tileCacheDirName);

/// Builds a [TileProvider] that stores every tile the user views on disk and
/// serves it from there afterwards, including when offline.
///
/// Tiles are only cached when requested by the map; there is no bulk
/// prefetching (OpenStreetMap tile usage policy).
///
/// [cacheDir] overrides the default location (used by tests).
TileProvider createCachedTileProvider(AppPaths paths, {String? cacheDir}) {
  return CachedTileProvider(
    store: FileCacheStore(cacheDir ?? tileCacheDir(paths)),
    cachePolicy: CachePolicy.forceCache,
    maxStale: tileCacheMaxStale,
  );
}
