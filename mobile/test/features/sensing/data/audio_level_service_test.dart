import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/services/permission_service.dart';
import 'package:mobile/features/sensing/data/audio_level_service.dart';
import 'package:mobile/features/sensing/domain/rolling_db_window.dart';

class FakeSource implements AudioLevelSource {
  late final StreamController<DbSample> controller = StreamController<DbSample>(
    onCancel: () => cancelled = true,
  );
  bool cancelled = false;
  int listens = 0;

  @override
  Stream<DbSample> samples() {
    listens++;
    return controller.stream;
  }
}

class FakePermissions implements PermissionService {
  FakePermissions({this.granted = true, this.grantOnRequest = true});

  bool granted;
  bool grantOnRequest;
  int requests = 0;

  @override
  Future<bool> isGranted(AppPermission permission) async => granted;

  @override
  Future<bool> request(AppPermission permission) async {
    requests++;
    granted = grantOnRequest;
    return granted;
  }

  @override
  Future<bool> openSettings() async => true;
}

void main() {
  final t0 = DateTime(2025, 1, 1, 12);

  test('windowed stream emits Leq, min and max of known values', () async {
    final source = FakeSource();
    final service = AudioLevelService(
      source: source,
      permissions: FakePermissions(),
    );
    final emitted = <DbStats>[];
    service.stats.listen(emitted.add);

    expect(await service.start(), AudioStartResult.started);
    source.controller.add(DbSample(timestamp: t0, db: 50));
    source.controller.add(
      DbSample(timestamp: t0.add(const Duration(seconds: 1)), db: 60),
    );
    await pumpEventQueue();

    expect(emitted, hasLength(2));
    expect(emitted.first.leq, closeTo(50, 1e-9));
    final expectedLeq =
        10 * (math.log((math.pow(10, 5) + math.pow(10, 6)) / 2) / math.ln10);
    expect(emitted.last.leq, closeTo(expectedLeq, 1e-9));
    expect(emitted.last.min, 50);
    expect(emitted.last.max, 60);
    await service.dispose();
  });

  test('samples older than the window drop out of the stats', () async {
    final source = FakeSource();
    final service = AudioLevelService(
      source: source,
      permissions: FakePermissions(),
    );
    final emitted = <DbStats>[];
    service.stats.listen(emitted.add);
    await service.start();

    source.controller.add(DbSample(timestamp: t0, db: 90));
    source.controller.add(
      DbSample(timestamp: t0.add(const Duration(seconds: 10)), db: 40),
    );
    await pumpEventQueue();

    expect(emitted.last.min, 40);
    expect(emitted.last.max, 40);
    await service.dispose();
  });

  test('stop cancels the source subscription', () async {
    final source = FakeSource();
    final service = AudioLevelService(
      source: source,
      permissions: FakePermissions(),
    );
    await service.start();
    expect(service.isRunning, isTrue);
    expect(source.cancelled, isFalse);

    await service.stop();

    expect(source.cancelled, isTrue);
    expect(service.isRunning, isFalse);
    await service.dispose();
  });

  test('requests permission and does not start when denied', () async {
    final source = FakeSource();
    final permissions = FakePermissions(granted: false, grantOnRequest: false);
    final service = AudioLevelService(source: source, permissions: permissions);

    expect(await service.start(), AudioStartResult.permissionDenied);

    expect(permissions.requests, 1);
    expect(source.listens, 0);
    expect(service.isRunning, isFalse);
    await service.dispose();
  });

  test('starts after permission is granted on request', () async {
    final source = FakeSource();
    final permissions = FakePermissions(granted: false, grantOnRequest: true);
    final service = AudioLevelService(source: source, permissions: permissions);

    expect(await service.start(), AudioStartResult.started);
    expect(permissions.requests, 1);
    await service.dispose();
  });

  test('second start while running does not subscribe again', () async {
    final source = FakeSource();
    final service = AudioLevelService(
      source: source,
      permissions: FakePermissions(),
    );
    await service.start();

    expect(await service.start(), AudioStartResult.alreadyRunning);
    expect(source.listens, 1);
    await service.dispose();
  });

  test('source errors are forwarded on the stats stream', () async {
    final source = FakeSource();
    final service = AudioLevelService(
      source: source,
      permissions: FakePermissions(),
    );
    final errors = <Object>[];
    service.stats.listen((_) {}, onError: errors.add);
    await service.start();

    source.controller.addError(StateError('mic busy'));
    await pumpEventQueue();

    expect(errors, hasLength(1));
    await service.dispose();
  });
}
