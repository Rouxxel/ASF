import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/services/permission_service.dart';
import 'package:mobile/features/sensing/data/location_service.dart';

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

class FakeLocationSource implements LocationSource {
  bool enabled = true;
  bool throwOnRead = false;
  final controller = StreamController<LocationFix>.broadcast();

  @override
  Future<bool> isServiceEnabled() async => enabled;

  @override
  Future<LocationFix> currentPosition() async {
    if (throwOnRead) throw StateError('no fix');
    return _fix(1, 2);
  }

  @override
  Stream<LocationFix> positions() => controller.stream;
}

LocationFix _fix(double lat, double lng) => LocationFix(
  latitude: lat,
  longitude: lng,
  accuracyMeters: 5,
  timestamp: DateTime(2026, 1, 1),
);

void main() {
  late FakeLocationSource source;
  late FakePermissions permissions;
  late LocationService service;

  setUp(() {
    source = FakeLocationSource();
    permissions = FakePermissions();
    service = LocationService(source: source, permissions: permissions);
  });

  test('currentPosition returns the one-shot fix with accuracy', () async {
    final result = await service.currentPosition();
    expect(result.isSuccess, isTrue);
    expect(result.fix!.latitude, 1);
    expect(result.fix!.longitude, 2);
    expect(result.fix!.accuracyMeters, 5);
  });

  test('positions passes the stream through in order', () async {
    final result = await service.positions();
    expect(result.isSuccess, isTrue);
    final received = <LocationFix>[];
    final sub = result.stream!.listen(received.add);
    source.controller
      ..add(_fix(1, 1))
      ..add(_fix(2, 2));
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();
    expect(received.map((f) => f.latitude), [1, 2]);
  });

  test('disabled location is a typed failure, not an exception', () async {
    source.enabled = false;
    final one = await service.currentPosition();
    expect(one.failure, LocationFailure.serviceDisabled);
    expect(one.fix, isNull);
    final stream = await service.positions();
    expect(stream.failure, LocationFailure.serviceDisabled);
    expect(stream.stream, isNull);
    expect(await service.isServiceEnabled(), isFalse);
  });

  test('denied permission is a typed failure', () async {
    permissions = FakePermissions(granted: false, grantOnRequest: false);
    service = LocationService(source: source, permissions: permissions);
    final result = await service.currentPosition();
    expect(result.failure, LocationFailure.permissionDenied);
    expect(permissions.requests, 1);
  });

  test('permission is requested when not yet granted', () async {
    permissions = FakePermissions(granted: false, grantOnRequest: true);
    service = LocationService(source: source, permissions: permissions);
    expect((await service.currentPosition()).isSuccess, isTrue);
  });

  test('source errors map to unavailable', () async {
    source.throwOnRead = true;
    final result = await service.currentPosition();
    expect(result.failure, LocationFailure.unavailable);
  });
}
