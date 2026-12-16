import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

/// Runtime permissions the app may ask for.
enum AppPermission { microphone, location, camera, notifications }

/// Permissions that must be granted before a walk can start.
/// Camera is requested just in time by the photo and scan features.
/// Notifications (Android 13+) are optional: requested at the first walk
/// START, and denial never blocks a walk.
const Set<AppPermission> requiredPermissions = {
  AppPermission.microphone,
  AppPermission.location,
};

/// Abstraction over the platform permission API so tests can use fakes.
abstract class PermissionService {
  Future<bool> isGranted(AppPermission permission);

  /// Requests the permission and returns whether it is now granted.
  Future<bool> request(AppPermission permission);

  /// Opens the system settings page for this app.
  Future<bool> openSettings();
}

/// [PermissionService] backed by `permission_handler`.
class PermissionHandlerService implements PermissionService {
  const PermissionHandlerService();

  ph.Permission _map(AppPermission permission) => switch (permission) {
    AppPermission.microphone => ph.Permission.microphone,
    AppPermission.location => ph.Permission.locationWhenInUse,
    AppPermission.camera => ph.Permission.camera,
    AppPermission.notifications => ph.Permission.notification,
  };

  @override
  Future<bool> isGranted(AppPermission permission) =>
      _map(permission).isGranted;

  @override
  Future<bool> request(AppPermission permission) async {
    final status = await _map(permission).request();
    return status.isGranted;
  }

  @override
  Future<bool> openSettings() => ph.openAppSettings();
}

final permissionServiceProvider = Provider<PermissionService>(
  (ref) => const PermissionHandlerService(),
);

/// True when every permission in [requiredPermissions] is granted.
/// Invalidate after a request to re-check.
final requiredPermissionsGrantedProvider = FutureProvider<bool>((ref) async {
  final service = ref.watch(permissionServiceProvider);
  for (final permission in requiredPermissions) {
    if (!await service.isGranted(permission)) return false;
  }
  return true;
});
