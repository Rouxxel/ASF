import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile/core/services/app_paths.dart';
import 'package:mobile/core/services/permission_service.dart';
import 'package:path/path.dart' as p;

/// Longest allowed edge of a stored photo, in pixels.
const int photoMaxEdge = 1280;

/// JPEG quality (0-100) of a stored photo.
const int photoJpegQuality = 80;

/// Directory under the documents dir where photos are stored.
const String photosDirName = 'photos';

/// Thrown when the camera permission is not granted.
class CameraPermissionDeniedException implements Exception {
  const CameraPermissionDeniedException();

  @override
  String toString() => 'Camera permission denied';
}

/// Takes a picture and returns the path of the (already downscaled and
/// JPEG-compressed) temporary file, or null if the user cancelled.
abstract class PhotoPicker {
  Future<String?> pickFromCamera({required int maxEdge, required int quality});
}

/// [PhotoPicker] backed by `image_picker`, which downsizes and compresses.
class ImagePickerPhotoPicker implements PhotoPicker {
  ImagePickerPhotoPicker([ImagePicker? picker])
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<String?> pickFromCamera({
    required int maxEdge,
    required int quality,
  }) async {
    final file = await _picker.pickImage(
      source: ImageSource.camera,
      maxWidth: maxEdge.toDouble(),
      maxHeight: maxEdge.toDouble(),
      imageQuality: quality,
    );
    return file?.path;
  }
}

/// Captures spot photos and stores them in the app documents directory.
abstract class PhotoService {
  /// Opens the camera and stores the result under `photos/`.
  ///
  /// Returns the path relative to the documents directory, or null when the
  /// user cancels. Throws [CameraPermissionDeniedException] when the camera
  /// permission is denied.
  Future<String?> capture();
}

class DefaultPhotoService implements PhotoService {
  DefaultPhotoService({
    required this.picker,
    required this.permissions,
    required this.paths,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final PhotoPicker picker;
  final PermissionService permissions;
  final AppPaths paths;
  final DateTime Function() _clock;

  @override
  Future<String?> capture() async {
    if (!await permissions.request(AppPermission.camera)) {
      throw const CameraPermissionDeniedException();
    }
    final picked = await picker.pickFromCamera(
      maxEdge: photoMaxEdge,
      quality: photoJpegQuality,
    );
    if (picked == null) return null;

    final dir = Directory(p.join(paths.root, photosDirName));
    await dir.create(recursive: true);
    final name = 'photo_${_clock().microsecondsSinceEpoch}.jpg';
    final target = File(p.join(dir.path, name));
    await File(picked).copy(target.path);
    try {
      await File(picked).delete();
    } on FileSystemException {
      // Temp file cleanup is best effort.
    }
    return paths.toRelative(target.path);
  }
}

final photoServiceProvider = FutureProvider<PhotoService>((ref) async {
  final paths = await ref.watch(appPathsProvider.future);
  return DefaultPhotoService(
    picker: ImagePickerPhotoPicker(),
    permissions: ref.watch(permissionServiceProvider),
    paths: paths,
  );
});
