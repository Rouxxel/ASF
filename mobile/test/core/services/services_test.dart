import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/services/app_paths.dart';
import 'package:mobile/core/services/battery_service.dart';
import 'package:mobile/core/services/permission_service.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;

class MockPermissionService extends Mock implements PermissionService {}

class FakeBatteryService implements BatteryService {
  @override
  Future<int> getLevel() async => 80;

  @override
  Stream<int> get levelStream => Stream.fromIterable([80, 79]);
}

Future<bool> _granted(Set<AppPermission> grantedSet) async {
  final service = MockPermissionService();
  when(() => service.isGranted(any())).thenAnswer(
    (inv) async => grantedSet.contains(inv.positionalArguments.first),
  );
  final container = ProviderContainer(
    overrides: [permissionServiceProvider.overrideWithValue(service)],
  );
  addTearDown(container.dispose);
  return container.read(requiredPermissionsGrantedProvider.future);
}

void main() {
  group('AppPaths', () {
    final root = p.join('base', 'docs');
    final paths = AppPaths(root);

    test('round trips a nested path', () {
      final absolute = p.join(root, 'walks', '1', 'photo.jpg');
      final relative = paths.toRelative(absolute);
      expect(relative, 'walks/1/photo.jpg');
      expect(paths.toAbsolute(relative), absolute);
    });

    test('toAbsolute follows a changed root', () {
      final moved = AppPaths(p.join('other', 'root'));
      expect(
        moved.toAbsolute('walks/1/photo.jpg'),
        p.join('other', 'root', 'walks', '1', 'photo.jpg'),
      );
    });

    test('toRelative rejects paths outside the root', () {
      expect(
        () => paths.toRelative(p.join('elsewhere', 'a.jpg')),
        throwsArgumentError,
      );
    });
  });

  group('requiredPermissionsGrantedProvider', () {
    setUpAll(() => registerFallbackValue(AppPermission.microphone));

    test('true when all required permissions are granted', () async {
      expect(await _granted(requiredPermissions), isTrue);
    });

    test('false when all are denied', () async {
      expect(await _granted({}), isFalse);
    });

    test('false when only some are granted', () async {
      expect(await _granted({AppPermission.microphone}), isFalse);
      expect(await _granted({AppPermission.location}), isFalse);
    });

    test('camera is not required', () async {
      expect(
        await _granted({AppPermission.microphone, AppPermission.location}),
        isTrue,
      );
    });

    test('notifications exist but are optional', () async {
      expect(AppPermission.values, contains(AppPermission.notifications));
      expect(requiredPermissions, {
        AppPermission.microphone,
        AppPermission.location,
      });
      expect(
        await _granted({AppPermission.microphone, AppPermission.location}),
        isTrue,
      );
      expect(await _granted({AppPermission.notifications}), isFalse);
    });
  });

  group('batteryLevelProvider', () {
    test('exposes the service level stream', () async {
      final container = ProviderContainer(
        overrides: [
          batteryServiceProvider.overrideWithValue(FakeBatteryService()),
        ],
      );
      addTearDown(container.dispose);
      expect(
        await container.read(batteryServiceProvider).levelStream.first,
        80,
      );
    });
  });
}
