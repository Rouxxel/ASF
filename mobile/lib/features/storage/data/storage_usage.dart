import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/db/app_database.dart' show AppDatabase;
import '../../../core/db/database_provider.dart';
import '../../../core/services/app_paths.dart';
import '../../map/data/tile_cache.dart';
import '../../spots/data/spot_providers.dart';
import '../../spots/domain/spot.dart';

/// File name of the app database in the app documents directory.
const String databaseFileName = 'asf.sqlite';

/// Suffixes of SQLite side files stored next to the database file.
const List<String> databaseSideFileSuffixes = ['-wal', '-shm', '-journal'];

/// Bytes used on disk by one spot's scan (`.glb`) and photo.
class SpotStorageUsage {
  const SpotStorageUsage({
    required this.spotId,
    required this.title,
    required this.glbBytes,
    required this.photoBytes,
  });

  final int spotId;
  final String title;
  final int glbBytes;
  final int photoBytes;

  int get totalBytes => glbBytes + photoBytes;
}

/// Number of recorded walks and sound readings in the database.
class WalkDataCounts {
  const WalkDataCounts({required this.walks, required this.readings});

  static const zero = WalkDataCounts(walks: 0, readings: 0);

  final int walks;
  final int readings;
}

/// Storage used by the app: spots (with a per-spot breakdown), walk data in
/// the database and the map tile cache.
class StorageUsage {
  const StorageUsage(
    this.spots, {
    this.walkDataBytes = 0,
    this.walkCount = 0,
    this.readingCount = 0,
    this.tileCacheBytes = 0,
  });

  final List<SpotStorageUsage> spots;

  /// Size of the database file and its side files.
  final int walkDataBytes;
  final int walkCount;
  final int readingCount;

  /// Size of all files under the tile cache directory.
  final int tileCacheBytes;

  int get glbBytes => spots.fold(0, (sum, s) => sum + s.glbBytes);
  int get photoBytes => spots.fold(0, (sum, s) => sum + s.photoBytes);
  int get totalBytes => glbBytes + photoBytes + walkDataBytes + tileCacheBytes;
}

/// Measures the files of [spots], the database file and the tile cache on
/// disk. Spots without an id are skipped. Missing or unreadable files and
/// folders count as 0 bytes.
Future<StorageUsage> calculateStorageUsage(
  List<Spot> spots,
  AppPaths paths, {
  WalkDataCounts counts = WalkDataCounts.zero,
}) async {
  final result = <SpotStorageUsage>[];
  for (final spot in spots) {
    final id = spot.id;
    if (id == null) continue;
    result.add(
      SpotStorageUsage(
        spotId: id,
        title: spot.title,
        glbBytes: await _fileBytes(paths, spot.glbPath),
        photoBytes: await _fileBytes(paths, spot.photoPath),
      ),
    );
  }
  return StorageUsage(
    result,
    walkDataBytes: await databaseBytes(paths),
    walkCount: counts.walks,
    readingCount: counts.readings,
    tileCacheBytes: await directoryBytes(tileCacheDir(paths)),
  );
}

/// Size of the database file plus its `-wal`, `-shm` and `-journal` files.
Future<int> databaseBytes(AppPaths paths) async {
  final base = p.join(paths.root, databaseFileName);
  var total = await _length(File(base));
  for (final suffix in databaseSideFileSuffixes) {
    total += await _length(File('$base$suffix'));
  }
  return total;
}

/// Total size of all files under [path], recursively. A missing directory
/// counts as 0.
Future<int> directoryBytes(String path) async {
  final dir = Directory(path);
  try {
    if (!await dir.exists()) return 0;
    var total = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) total += await _length(entity);
    }
    return total;
  } on FileSystemException {
    return 0;
  }
}

/// Counts walks and sound readings in [database].
Future<WalkDataCounts> countWalkData(AppDatabase database) async {
  Future<int> count(TableInfo<Table, dynamic> table) async {
    final c = countAll();
    final row = await (database.selectOnly(table)..addColumns([c])).getSingle();
    return row.read(c) ?? 0;
  }

  return WalkDataCounts(
    walks: await count(database.walkSessions),
    readings: await count(database.soundReadings),
  );
}

Future<int> _fileBytes(AppPaths paths, String? relative) async {
  if (relative == null || relative.isEmpty) return 0;
  return _length(File(paths.toAbsolute(relative)));
}

Future<int> _length(File file) async {
  try {
    return await file.exists() ? await file.length() : 0;
  } on FileSystemException {
    return 0;
  }
}

/// Current storage usage; recomputed when the spots change.
final storageUsageProvider = FutureProvider<StorageUsage>((ref) async {
  final spots = await ref.watch(spotsProvider.future);
  final paths = await ref.watch(appPathsProvider.future);
  final counts = await countWalkData(ref.watch(databaseProvider));
  return calculateStorageUsage(spots, paths, counts: counts);
});
