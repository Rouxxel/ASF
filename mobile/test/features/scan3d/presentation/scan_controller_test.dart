import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/db/app_database.dart' as db;
import 'package:mobile/core/db/database_provider.dart';
import 'package:mobile/core/services/app_paths.dart';
import 'package:mobile/core/services/battery_service.dart';
import 'package:mobile/core/services/permission_service.dart';
import 'package:mobile/features/scan3d/data/ar_channel.dart';
import 'package:mobile/features/scan3d/data/ar_providers.dart';
import 'package:mobile/features/scan3d/data/heading_service.dart';
import 'package:mobile/features/scan3d/domain/scan_models.dart';
import 'package:mobile/features/scan3d/presentation/scan_controller.dart';
import 'package:mobile/features/sensing/data/audio_level_service.dart';
import 'package:mobile/features/sensing/data/audio_providers.dart';
import 'package:mobile/features/sensing/data/location_providers.dart';
import 'package:mobile/features/sensing/data/location_service.dart';

class FakeAudioSource implements AudioLevelSource {
  final StreamController<DbSample> controller =
      StreamController<DbSample>.broadcast();

  @override
  Stream<DbSample> samples() => controller.stream;
}

class FakeLocationSource implements LocationSource {
  FakeLocationSource({this.accuracy = 5});

  double accuracy;

  @override
  Future<bool> isServiceEnabled() async => true;

  @override
  Future<LocationFix> currentPosition() async => LocationFix(
    latitude: 40.5,
    longitude: -3.5,
    accuracyMeters: accuracy,
    timestamp: DateTime(2025),
  );

  @override
  Stream<LocationFix> positions() => const Stream.empty();
}

class FakeBattery implements BatteryService {
  int level = 100;
  final StreamController<int> controller = StreamController<int>.broadcast();

  @override
  Future<int> getLevel() async => level;

  @override
  Stream<int> get levelStream => controller.stream;
}

class FakePermissions implements PermissionService {
  FakePermissions({this.camera = true});

  final bool camera;

  @override
  Future<bool> isGranted(AppPermission permission) async =>
      permission != AppPermission.camera || camera;

  @override
  Future<bool> request(AppPermission permission) async =>
      permission != AppPermission.camera || camera;

  @override
  Future<bool> openSettings() async => true;
}

/// [FakeArChannel] whose pose stream can also emit errors.
class TestArChannel extends FakeArChannel {
  TestArChannel({super.support, super.result});

  final StreamController<ScanPoseEvent> _events =
      StreamController<ScanPoseEvent>.broadcast();

  @override
  void emit(ScanPoseEvent event) => _events.add(event);

  void emitError(Object error) => _events.addError(error);

  @override
  Stream<ScanPoseEvent> poseEvents() => _events.stream;
}

ScanPoseEvent pose(
  int offsetMs, {
  String state = 'TRACKING',
  int points = 10,
}) => ScanPoseEvent(
  offsetMs: offsetMs,
  x: offsetMs / 1000,
  y: 1,
  z: 2,
  trackingState: state,
  pointCount: points,
);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  const root = '/docs';
  late db.AppDatabase database;
  late TestArChannel ar;
  late FakeAudioSource audio;
  late FakeLocationSource location;
  late FakeBattery battery;
  late ProviderContainer container;
  var sampleSecond = 0;

  ProviderContainer makeContainer({bool camera = true}) {
    return ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        arChannelProvider.overrideWithValue(ar),
        audioLevelSourceProvider.overrideWithValue(audio),
        locationSourceProvider.overrideWithValue(location),
        batteryServiceProvider.overrideWithValue(battery),
        permissionServiceProvider.overrideWithValue(
          FakePermissions(camera: camera),
        ),
        headingServiceProvider.overrideWithValue(FakeHeadingService(123)),
        appPathsProvider.overrideWith((ref) async => AppPaths(root)),
        scanClockProvider.overrideWithValue(() => DateTime(2025, 3, 4, 10)),
      ],
    );
  }

  setUp(() {
    database = db.AppDatabase.memory();
    ar = TestArChannel(
      support: const ArSupport(arcore: true, depth: true),
      result: const ScanResult(glbPath: '$root/scans/a.glb', sizeBytes: 1234),
    );
    audio = FakeAudioSource();
    location = FakeLocationSource();
    battery = FakeBattery();
    container = makeContainer();
    sampleSecond = 0;
  });

  tearDown(() async {
    container.dispose();
    await database.close();
  });

  ScanState read() => container.read(scanControllerProvider);
  ScanController controller() =>
      container.read(scanControllerProvider.notifier);

  void emitDb(double v, {bool newWindow = false}) {
    if (newWindow) sampleSecond += 10;
    audio.controller.add(
      DbSample(
        timestamp: DateTime(2025).add(Duration(seconds: sampleSecond)),
        db: v,
      ),
    );
  }

  Future<void> pumpMs(WidgetTester tester, int ms) async {
    await tester.pump(Duration(milliseconds: ms));
    await tester.pump();
  }

  /// Lets pending database work finish in real time.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }
  }

  /// Reads data from the database with real async time.
  Future<T> real<T>(WidgetTester tester, Future<T> Function() body) async {
    final result = await tester.runAsync(() async {
      final value = await body();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return value;
    });
    return result as T;
  }

  Future<void> begin(WidgetTester tester) async {
    await controller().start();
    await tester.pump();
    expect(read().status, ScanStatus.scanning);
  }

  Future<List<Object>> stored(WidgetTester tester) async {
    return real(tester, () async {
      final spots = await database.select(database.spots).get();
      final wps = await database.select(database.spot3dWaypoints).get();
      return [spots, wps];
    });
  }

  testWidgets('supported device reaches ready, unsupported does not', (
    tester,
  ) async {
    read();
    await tester.pump();
    await tester.pump();
    expect(read().status, ScanStatus.ready);

    container.dispose();
    ar.support = const ArSupport(arcore: true, depth: false);
    container = makeContainer();
    read();
    await tester.pump();
    await tester.pump();
    expect(read().status, ScanStatus.unsupported);
    container.dispose();
  });

  testWidgets('auto-finalizes at 60 s and saves one spot with waypoints', (
    tester,
  ) async {
    read();
    await tester.pump();
    await begin(tester);
    expect(ar.startCalls, 1);

    emitDb(50);
    await tester.pump();
    ar.emit(pose(500));
    await tester.pump();
    emitDb(60, newWindow: true);
    await tester.pump();
    ar.emit(pose(1000));
    await tester.pump();
    ar.emit(pose(1500, state: 'PAUSED'));
    await tester.pump();
    expect(read().waypointCount, 2);

    await pumpMs(tester, 59000);
    expect(read().status, ScanStatus.scanning);
    await pumpMs(tester, 1000);
    await settle(tester);
    await tester.pump();
    expect(read().status, ScanStatus.saved);
    expect(ar.stopCalls, 1);

    final rows = await stored(tester);
    final spots = rows[0] as List<db.Spot>;
    final wps = rows[1] as List<db.Spot3dWaypoint>;
    expect(spots, hasLength(1));
    expect(spots.single.glbPath, 'scans/a.glb');
    expect(spots.single.glbSizeBytes, 1234);
    expect(spots.single.latitude, 40.5);
    expect(spots.single.headingDeg, 123);
    expect(spots.single.dbAvg, closeTo(57.4, 0.1));
    expect(read().savedSpotId, spots.single.id);

    expect(wps, hasLength(2));
    expect(wps[0].offsetMs, 500);
    expect(wps[0].dbValue, closeTo(50, 0.001));
    expect(wps[1].offsetMs, 1000);
    expect(wps[1].dbValue, closeTo(60, 0.001));
    expect(wps[1].spotId, spots.single.id);
    container.dispose();
  });

  testWidgets('channel failure at start moves to failed and saves nothing', (
    tester,
  ) async {
    read();
    await tester.pump();
    await tester.pump();
    ar.failure = const ArFailure('boom');
    await tester.runAsync(() => controller().start());
    await tester.pump();
    expect(read().status, ScanStatus.failed);
    expect(read().failure, ScanFailure.channelError);
    final rows = await stored(tester);
    expect(rows[0], isEmpty);
    expect(rows[1], isEmpty);
    container.dispose();
  });

  testWidgets('weak GPS fix fails the start', (tester) async {
    location.accuracy = 40;
    read();
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(Duration.zero);
      await controller().start();
    });
    await tester.pump();
    expect(read().status, ScanStatus.failed);
    expect(read().failure, ScanFailure.weakGps);
    expect(ar.startCalls, 0);
    container.dispose();
  });

  testWidgets('denied camera permission fails the start', (tester) async {
    container.dispose();
    container = makeContainer(camera: false);
    read();
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(Duration.zero);
      await controller().start();
    });
    await tester.pump();
    expect(read().failure, ScanFailure.cameraPermissionDenied);
    expect(ar.startCalls, 0);
    container.dispose();
  });

  testWidgets('a pose stream error fails the scan and saves nothing', (
    tester,
  ) async {
    read();
    await tester.pump();
    await begin(tester);
    emitDb(50);
    await tester.pump();
    ar.emit(pose(500));
    await tester.pump();

    ar.emitError(const ArFailure('lost'));
    await settle(tester);
    await tester.pump();

    expect(read().status, ScanStatus.failed);
    expect(read().failure, ScanFailure.channelError);
    final rows = await stored(tester);
    expect(rows[0], isEmpty);
    expect(rows[1], isEmpty);
    container.dispose();
  });

  testWidgets('a stopScan failure fails the scan and saves nothing', (
    tester,
  ) async {
    read();
    await tester.pump();
    await begin(tester);
    emitDb(50);
    ar.emit(pose(500));
    await pumpMs(tester, 30000);
    await tester.runAsync(() async {
      ar.failure = const ArFailure('export');
      await controller().stop();
    });
    await tester.pump();

    expect(read().status, ScanStatus.failed);
    final rows = await stored(tester);
    expect(rows[0], isEmpty);
    container.dispose();
  });

  testWidgets('low battery finalizes early and saves', (tester) async {
    read();
    await tester.pump();
    await begin(tester);
    emitDb(50);
    await tester.pump();
    ar.emit(pose(500));
    await pumpMs(tester, 5000);

    battery.controller.add(14);
    await settle(tester);
    await tester.pump();

    expect(read().status, ScanStatus.saved);
    expect(read().lowBatteryStop, isTrue);
    final rows = await stored(tester);
    expect(rows[0], hasLength(1));
    expect(rows[1], hasLength(1));
    container.dispose();
  });

  testWidgets('stop before 30 s asks for confirmation, discard saves nothing', (
    tester,
  ) async {
    read();
    await tester.pump();
    await begin(tester);
    emitDb(50);
    await tester.pump();
    ar.emit(pose(500));
    await pumpMs(tester, 10000);

    late ScanStopResult result;
    await tester.runAsync(() async => result = await controller().stop());
    expect(result, ScanStopResult.needsDiscardConfirmation);
    expect(read().status, ScanStatus.scanning);
    expect(ar.stopCalls, 0);

    await tester.runAsync(() => controller().discard());
    await tester.pump();
    expect(read().status, ScanStatus.ready);
    expect(ar.stopCalls, 1);
    final rows = await stored(tester);
    expect(rows[0], isEmpty);
    expect(rows[1], isEmpty);
    container.dispose();
  });

  testWidgets('manual stop after 30 s saves the spot', (tester) async {
    read();
    await tester.pump();
    await begin(tester);
    emitDb(50);
    await tester.pump();
    ar.emit(pose(500));
    await pumpMs(tester, 30000);

    late ScanStopResult result;
    await tester.runAsync(() async => result = await controller().stop());
    await tester.pump();
    expect(result, ScanStopResult.finished);
    expect(read().status, ScanStatus.saved);
    final rows = await stored(tester);
    expect(rows[0], hasLength(1));
    container.dispose();
  });

  test('heading from magnetometer is 0..360 and null without a field', () {
    expect(headingFromMagnetometer(0, 30), closeTo(0, 0.001));
    expect(headingFromMagnetometer(-30, 0), closeTo(90, 0.001));
    expect(headingFromMagnetometer(30, 0), closeTo(270, 0.001));
    expect(headingFromMagnetometer(0, 0), isNull);
  });
}
