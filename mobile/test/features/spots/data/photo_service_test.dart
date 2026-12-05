import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/services/app_paths.dart';
import 'package:mobile/core/services/permission_service.dart';
import 'package:mobile/features/spots/data/photo_service.dart';
import 'package:path/path.dart' as p;

class _FakePicker implements PhotoPicker {
  _FakePicker(this.result);

  String? result;
  int? maxEdge;
  int? quality;

  @override
  Future<String?> pickFromCamera({
    required int maxEdge,
    required int quality,
  }) async {
    this.maxEdge = maxEdge;
    this.quality = quality;
    return result;
  }
}

class _FakePermissions implements PermissionService {
  _FakePermissions({this.grant = true});

  final bool grant;
  final List<AppPermission> requested = [];

  @override
  Future<bool> isGranted(AppPermission permission) async => grant;

  @override
  Future<bool> request(AppPermission permission) async {
    requested.add(permission);
    return grant;
  }

  @override
  Future<bool> openSettings() async => true;
}

void main() {
  late Directory docs;
  late Directory scratch;

  setUp(() {
    docs = Directory.systemTemp.createTempSync('photo_docs_');
    scratch = Directory.systemTemp.createTempSync('photo_scratch_');
  });

  tearDown(() {
    docs.deleteSync(recursive: true);
    scratch.deleteSync(recursive: true);
  });

  DefaultPhotoService build(_FakePicker picker, _FakePermissions perms) =>
      DefaultPhotoService(
        picker: picker,
        permissions: perms,
        paths: AppPaths(docs.path),
      );

  test(
    'stores the picked photo under photos/ and returns a relative path',
    () async {
      final temp = File(p.join(scratch.path, 'shot.jpg'))
        ..writeAsBytesSync([1, 2, 3, 4]);
      final picker = _FakePicker(temp.path);
      final perms = _FakePermissions();

      final relative = await build(picker, perms).capture();

      expect(relative, isNotNull);
      expect(relative, startsWith('photos/'));
      expect(relative, endsWith('.jpg'));
      expect(p.isAbsolute(relative!), isFalse);
      final stored = File(AppPaths(docs.path).toAbsolute(relative));
      expect(stored.existsSync(), isTrue);
      expect(stored.readAsBytesSync(), [1, 2, 3, 4]);
      expect(perms.requested, [AppPermission.camera]);
      expect(picker.maxEdge, 1280);
      expect(picker.quality, 80);
    },
  );

  test('cancelled pick returns null and creates no file', () async {
    final result = await build(_FakePicker(null), _FakePermissions()).capture();

    expect(result, isNull);
    final photos = Directory(p.join(docs.path, 'photos'));
    expect(!photos.existsSync() || photos.listSync().isEmpty, isTrue);
  });

  test('denied camera permission throws and never opens the picker', () async {
    final picker = _FakePicker('unused');

    await expectLater(
      build(picker, _FakePermissions(grant: false)).capture(),
      throwsA(isA<CameraPermissionDeniedException>()),
    );
    expect(picker.maxEdge, isNull);
  });
}
