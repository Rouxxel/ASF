import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/db/app_database.dart' show AppDatabase, SpotsCompanion;
import '../../../core/db/database_provider.dart';
import '../../../core/services/app_paths.dart';
import '../../map/data/tile_cache.dart';
import '../../spots/data/photo_service.dart';

/// Directory name, under the app documents directory, where the native 3D
/// scanner writes `.glb` files (see `ArScanSession.kt`).
const String scansDirName = 'scans';

/// Bulk delete actions of the Storage screen.
///
/// Database deletes run in one transaction; files are removed afterwards and
/// the database is compacted (`VACUUM`) so the freed space shows up in the
/// file size. Settings (shared preferences) are never touched.
class StorageActions {
  StorageActions(this._db, this._paths);

  final AppDatabase _db;
  final AppPaths _paths;

  /// Deletes all `walk_sessions` and all `sound_readings` (including one-off
  /// readings without a walk). Spots, waypoints and files are kept.
  Future<void> deleteWalkData() async {
    await _db.transaction(() async {
      await _db.delete(_db.soundReadings).go();
      await _db.delete(_db.walkSessions).go();
    });
    await _compact();
  }

  /// Deletes every `.glb` file referenced by a spot or stored under the
  /// scans folder, all `spot_3d_waypoints`, and clears `glb_path` and
  /// `glb_size_bytes` on every spot. Spots and their photos are kept.
  Future<void> deleteScans() async {
    final glbPaths = await _db.transaction(() async {
      final paths = await _referencedPaths(glb: true, photo: false);
      await _db.delete(_db.spot3dWaypoints).go();
      await _db
          .update(_db.spots)
          .write(
            const SpotsCompanion(
              glbPath: Value(null),
              glbSizeBytes: Value(null),
            ),
          );
      return paths;
    });
    await _deleteFiles(glbPaths);
    await _emptyDirectory(
      p.join(_paths.root, scansDirName),
      where: (file) => p.extension(file.path).toLowerCase() == '.glb',
    );
    await _compact();
  }

  /// Deletes all walks, readings, spots and waypoints, the files referenced
  /// by spots, everything in the scans and photos folders, and the map tile
  /// cache. The folders themselves are kept (empty) so writers can reuse
  /// them. Settings are kept.
  Future<void> deleteAllData() async {
    final files = await _db.transaction(() async {
      final paths = await _referencedPaths(glb: true, photo: true);
      await _db.delete(_db.spot3dWaypoints).go();
      await _db.delete(_db.soundReadings).go();
      await _db.delete(_db.walkSessions).go();
      await _db.delete(_db.spots).go();
      return paths;
    });
    await _deleteFiles(files);
    for (final dir in [
      p.join(_paths.root, scansDirName),
      p.join(_paths.root, photosDirName),
      tileCacheDir(_paths),
    ]) {
      await _emptyDirectory(dir);
    }
    await _compact();
  }

  Future<List<String>> _referencedPaths({
    required bool glb,
    required bool photo,
  }) async {
    final rows = await _db.select(_db.spots).get();
    return [
      for (final row in rows) ...[
        if (glb && row.glbPath != null) row.glbPath!,
        if (photo && row.photoPath != null) row.photoPath!,
      ],
    ].where((path) => path.isNotEmpty).toList();
  }

  Future<void> _deleteFiles(List<String> relativePaths) async {
    for (final relative in relativePaths) {
      final file = File(_paths.toAbsolute(relative));
      if (await file.exists()) await file.delete();
    }
  }

  /// Deletes the contents of [path] (all of them, or only files matching
  /// [where]). A missing directory is ignored.
  Future<void> _emptyDirectory(
    String path, {
    bool Function(File file)? where,
  }) async {
    final dir = Directory(path);
    if (!await dir.exists()) return;
    if (where == null) {
      await for (final entity in dir.list(followLinks: false)) {
        await entity.delete(recursive: true);
      }
      return;
    }
    final matches = <File>[];
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File && where(entity)) matches.add(entity);
    }
    for (final file in matches) {
      await file.delete();
    }
  }

  /// Rebuilds the database file without free pages and folds the write-ahead
  /// log back into it. `VACUUM` cannot run inside a transaction, so callers
  /// run this after their delete transaction has committed. In WAL mode the
  /// vacuumed pages land in the `-wal` file first; the `TRUNCATE` checkpoint
  /// copies them into the main file, shrinks it and empties the log. Outside
  /// WAL mode the checkpoint is a no-op.
  Future<void> _compact() async {
    await _db.customStatement('VACUUM');
    await _db.customStatement('PRAGMA wal_checkpoint(TRUNCATE)');
  }
}

/// Storage delete actions bound to the app database and documents folder.
/// Override in tests with a fake.
final storageActionsProvider = FutureProvider<StorageActions>((ref) async {
  final paths = await ref.watch(appPathsProvider.future);
  return StorageActions(ref.watch(databaseProvider), paths);
});
