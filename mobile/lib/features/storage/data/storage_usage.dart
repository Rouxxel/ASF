import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/app_paths.dart';
import '../../spots/data/spot_providers.dart';
import '../../spots/domain/spot.dart';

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

/// Storage used by all spots, with a per-spot breakdown.
class StorageUsage {
  const StorageUsage(this.spots);

  final List<SpotStorageUsage> spots;

  int get glbBytes => spots.fold(0, (sum, s) => sum + s.glbBytes);
  int get photoBytes => spots.fold(0, (sum, s) => sum + s.photoBytes);
  int get totalBytes => glbBytes + photoBytes;
}

/// Measures the files of [spots] on disk. Spots without an id are skipped.
/// Missing or unreadable files count as 0 bytes.
Future<StorageUsage> calculateStorageUsage(
  List<Spot> spots,
  AppPaths paths,
) async {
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
  return StorageUsage(result);
}

Future<int> _fileBytes(AppPaths paths, String? relative) async {
  if (relative == null || relative.isEmpty) return 0;
  try {
    final file = File(paths.toAbsolute(relative));
    return await file.exists() ? await file.length() : 0;
  } on FileSystemException {
    return 0;
  }
}

/// Current storage usage; recomputed when the spots change.
final storageUsageProvider = FutureProvider<StorageUsage>((ref) async {
  final spots = await ref.watch(spotsProvider.future);
  final paths = await ref.watch(appPathsProvider.future);
  return calculateStorageUsage(spots, paths);
});
