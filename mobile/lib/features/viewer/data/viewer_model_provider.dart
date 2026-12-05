import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../scan3d/data/waypoint_repository.dart';
import '../domain/glb_marker_injector.dart';

/// Marker radius used when the waypoints give no usable extent.
const double defaultMarkerRadius = 0.05;

/// Marker radius as a fraction of the waypoint bounding box diagonal.
const double markerRadiusFraction = 0.01;

/// Directory that holds the generated display models.
final viewerCacheDirProvider = FutureProvider<Directory>((ref) async {
  final base = await getTemporaryDirectory();
  return Directory(p.join(base.path, 'viewer_models'));
});

/// Waypoints of one spot, ordered by scan time.
final spotWaypointsProvider = FutureProvider.family<List<Waypoint>, int>(
  (ref, spotId) => ref.watch(waypointRepositoryProvider).listBySpot(spotId),
);

/// Path of the `.glb` to display for a spot: the stored scan plus waypoint
/// markers, written to the cache directory. Falls back to [originalPath]
/// when there are no waypoints. The stored scan is never modified.
final viewerDisplayPathProvider =
    FutureProvider.family<String, ({int spotId, String originalPath})>((
      ref,
      key,
    ) async {
      final waypoints = await ref.watch(
        spotWaypointsProvider(key.spotId).future,
      );
      final cacheDir = await ref.watch(viewerCacheDirProvider.future);
      return ViewerModelBuilder.build(
        spotId: key.spotId,
        originalPath: key.originalPath,
        waypoints: waypoints,
        cacheDir: cacheDir,
      );
    });

/// Builds and caches display models.
abstract final class ViewerModelBuilder {
  /// Returns the path of the display model for the scan at [originalPath].
  ///
  /// The file name encodes the scan file (path, size, modified time) and the
  /// waypoints, so an existing cached file is reused when nothing changed.
  /// Older cached files of the same spot are removed.
  static Future<String> build({
    required int spotId,
    required String originalPath,
    required List<Waypoint> waypoints,
    required Directory cacheDir,
  }) async {
    if (waypoints.isEmpty) return originalPath;
    final original = File(originalPath);
    final stat = await original.stat();
    final key = _fingerprint([
      originalPath,
      stat.size,
      stat.modified.millisecondsSinceEpoch,
      for (final w in waypoints) ...[w.x, w.y, w.z, w.dbValue],
    ]);
    final prefix = 'spot_${spotId}_';
    final target = File(p.join(cacheDir.path, '$prefix$key.glb'));
    if (await target.exists()) return target.path;

    final bytes = await original.readAsBytes();
    final marked = GlbMarkerInjector.inject(bytes, [
      for (final w in waypoints) GlbWaypoint(w.x, w.y, w.z, w.dbValue),
    ], markerRadius: markerRadiusFor(waypoints));
    await cacheDir.create(recursive: true);
    await _removeStale(cacheDir, prefix);
    final temp = File('${target.path}.tmp');
    await temp.writeAsBytes(marked, flush: true);
    await temp.rename(target.path);
    return target.path;
  }

  /// About 1% of the waypoint bounding box diagonal, or
  /// [defaultMarkerRadius] when all waypoints coincide.
  static double markerRadiusFor(List<Waypoint> waypoints) {
    if (waypoints.isEmpty) return defaultMarkerRadius;
    var minX = double.infinity, minY = double.infinity, minZ = double.infinity;
    var maxX = -double.infinity,
        maxY = -double.infinity,
        maxZ = -double.infinity;
    for (final w in waypoints) {
      minX = math.min(minX, w.x);
      minY = math.min(minY, w.y);
      minZ = math.min(minZ, w.z);
      maxX = math.max(maxX, w.x);
      maxY = math.max(maxY, w.y);
      maxZ = math.max(maxZ, w.z);
    }
    final diagonal = math.sqrt(
      math.pow(maxX - minX, 2) +
          math.pow(maxY - minY, 2) +
          math.pow(maxZ - minZ, 2),
    );
    if (!diagonal.isFinite || diagonal <= 0) return defaultMarkerRadius;
    return diagonal * markerRadiusFraction;
  }

  static Future<void> _removeStale(Directory dir, String prefix) async {
    await for (final entity in dir.list()) {
      if (entity is File && p.basename(entity.path).startsWith(prefix)) {
        try {
          await entity.delete();
        } on FileSystemException {
          // Ignore: a stale cache file is harmless.
        }
      }
    }
  }

  /// FNV-1a 64-bit hash of [parts], stable across runs.
  static String _fingerprint(List<Object> parts) {
    final data = Uint8List.fromList(utf8.encode(parts.join('|')));
    var hash = BigInt.parse('cbf29ce484222325', radix: 16);
    final prime = BigInt.parse('100000001b3', radix: 16);
    final mask = (BigInt.one << 64) - BigInt.one;
    for (final b in data) {
      hash = ((hash ^ BigInt.from(b)) * prime) & mask;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }
}
