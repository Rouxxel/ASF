import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/scan3d/data/waypoint_repository.dart';
import 'package:mobile/features/viewer/data/viewer_model_provider.dart';

Waypoint _wp(double x, double db) =>
    Waypoint(spotId: 1, x: x, y: 0, z: 0, dbValue: db, offsetMs: 0);

void main() {
  late Directory tmp;
  late File original;
  late Directory cache;
  final fixture = File('test/fixtures/sample.glb').readAsBytesSync();

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('viewer_model');
    original = File('${tmp.path}/scan.glb')..writeAsBytesSync(fixture);
    cache = Directory('${tmp.path}/cache');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<String> build(List<Waypoint> waypoints) => ViewerModelBuilder.build(
    spotId: 1,
    originalPath: original.path,
    waypoints: waypoints,
    cacheDir: cache,
  );

  test(
    'creates a cached display file and leaves the original unchanged',
    () async {
      final path = await build([_wp(0, 40), _wp(1, 70)]);
      expect(path, isNot(original.path));
      expect(path.startsWith(cache.path), isTrue);
      final shown = File(path).readAsBytesSync();
      expect(shown.length, greaterThan(fixture.length));
      expect(original.readAsBytesSync(), fixture);
    },
  );

  test('reuses the cached file when inputs are unchanged', () async {
    final waypoints = [_wp(0, 40), _wp(1, 70)];
    final first = await build(waypoints);
    final stamp = File(first).lastModifiedSync();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final second = await build(waypoints);
    expect(second, first);
    expect(File(second).lastModifiedSync(), stamp);
  });

  test(
    'builds a new file and drops the stale one when waypoints change',
    () async {
      final first = await build([_wp(0, 40)]);
      final second = await build([_wp(0, 90)]);
      expect(second, isNot(first));
      expect(File(first).existsSync(), isFalse);
      expect(File(second).existsSync(), isTrue);
    },
  );

  test('without waypoints the original path is returned', () async {
    expect(await build([]), original.path);
    expect(cache.existsSync(), isFalse);
  });

  test('marker radius is 1% of the diagonal with a default fallback', () {
    expect(
      ViewerModelBuilder.markerRadiusFor([_wp(0, 40), _wp(10, 40)]),
      closeTo(0.1, 1e-9),
    );
    expect(
      ViewerModelBuilder.markerRadiusFor([_wp(0, 40)]),
      defaultMarkerRadius,
    );
  });
}
