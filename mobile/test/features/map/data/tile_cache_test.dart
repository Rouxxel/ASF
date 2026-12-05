import 'dart:io';

import 'package:flutter_map_cache/flutter_map_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/services/app_paths.dart';
import 'package:mobile/features/map/data/tile_cache.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('tile_cache_test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('builds a cached provider with a temp cache dir', () {
    final provider = createCachedTileProvider(
      AppPaths(tmp.path),
      cacheDir: p.join(tmp.path, 'cache'),
    );
    expect(provider, isA<CachedTileProvider>());
    provider.dispose();
  });

  test('default cache dir is tile_cache under documents', () {
    expect(tileCacheDir(AppPaths(tmp.path)), p.join(tmp.path, 'tile_cache'));
  });

  test('max stale is 30 days', () {
    expect(tileCacheMaxStale, const Duration(days: 30));
  });
}
