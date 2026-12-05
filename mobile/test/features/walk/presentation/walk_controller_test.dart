import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/db/app_database.dart' as db;
import 'package:mobile/core/db/database_provider.dart';
import 'package:mobile/core/services/battery_service.dart';
import 'package:mobile/core/services/permission_service.dart';
import 'package:mobile/features/sensing/data/audio_level_service.dart';
import 'package:mobile/features/sensing/data/audio_providers.dart';
import 'package:mobile/features/sensing/data/location_providers.dart';
import 'package:mobile/features/sensing/data/location_service.dart';
import 'package:mobile/features/walk/presentation/walk_controller.dart';

class FakeAudioSource implements AudioLevelSource {
  final StreamController<DbSample> controller =
      StreamController<DbSample>.broadcast();

  @override
  Stream<DbSample> samples() => controller.stream;
}

class FakeLocationSource implements LocationSource {
  final StreamController<LocationFix> controller =
      StreamController<LocationFix>.broadcast();

  @override
  Future<bool> isServiceEnabled() async => true;

  @override
  Future<LocationFix> currentPosition() => throw UnimplementedError();

  @override
  Stream<LocationFix> positions() => controller.stream;
}

class FakeBattery implements BatteryService {
  final StreamController<int> controller = StreamController<int>.broadcast();

  @override
  Future<int> getLevel() async => 100;

  @override
  Stream<int> get levelStream => controller.stream;
}

class FakePermissions implements PermissionService {
  FakePermissions({this.granted = true});

  final bool granted;

  @override
  Future<bool> isGranted(AppPermission permission) async => granted;

  @override
  Future<bool> request(AppPermission permission) async => granted;

  @override
  Future<bool> openSettings() async => true;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late db.AppDatabase database;
  late FakeAudioSource audio;
  late FakeLocationSource location;
  late FakeBattery battery;
  late ProviderContainer container;
  late DateTime now;

  ProviderContainer makeContainer({bool permissionsGranted = true}) {
    return ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        audioLevelSourceProvider.overrideWithValue(audio),
        locationSourceProvider.overrideWithValue(location),
        batteryServiceProvider.overrideWithValue(battery),
        permissionServiceProvider.overrideWithValue(
          FakePermissions(granted: permissionsGranted),
        ),
        walkClockProvider.overrideWithValue(() => now),
      ],
    );
  }

  setUp(() {
    database = db.AppDatabase.memory();
    audio = FakeAudioSource();
    location = FakeLocationSource();
    battery = FakeBattery();
    now = DateTime(2025, 3, 4, 10);
    container = makeContainer();
  });

  tearDown(() async {
    container.dispose();
    await database.close();
  });

  void emitAudio(double dbValue) =>
      audio.controller.add(DbSample(timestamp: DateTime.now(), db: dbValue));

  void emitFix(double accuracy, {double lat = 40.0}) => location.controller.add(
    LocationFix(
      latitude: lat,
      longitude: -3.0,
      accuracyMeters: accuracy,
      timestamp: now,
    ),
  );

  WalkState read() => container.read(walkControllerProvider);
  WalkController controller() =>
      container.read(walkControllerProvider.notifier);

  Future<void> elapse(WidgetTester tester, Duration d) async {
    await tester.pump(d);
    await tester.pump();
  }

  testWidgets('10 seconds of running saves 3 readings', (tester) async {
    await controller().start();
    await tester.pump();
    expect(read().status, WalkStatus.running);

    emitAudio(50);
    emitFix(5);
    await elapse(tester, const Duration(seconds: 10));

    expect(read().saved, 3);
    expect(read().rejected, 0);
    container.dispose();
  });

  testWidgets('a reading with 30 m accuracy is rejected and counted', (
    tester,
  ) async {
    await controller().start();
    await tester.pump();

    emitAudio(50);
    emitFix(30);
    await elapse(tester, const Duration(seconds: 7));

    expect(read().saved, 0);
    expect(read().rejected, 2);
    expect(read().consecutiveRejected, 2);

    emitFix(5);
    await elapse(tester, kLogInterval);
    expect(read().saved, 1);
    expect(read().consecutiveRejected, 0);
    container.dispose();
  });

  testWidgets('battery 14% pauses saving and 16% resumes', (tester) async {
    await controller().start();
    await tester.pump();
    emitAudio(50);
    emitFix(5);

    battery.controller.add(14);
    await tester.pump();
    expect(read().status, WalkStatus.pausedLowBattery);
    await elapse(tester, const Duration(seconds: 6));
    expect(read().saved, 0);

    battery.controller.add(16);
    await tester.pump();
    expect(read().status, WalkStatus.running);
    await elapse(tester, kLogInterval);
    expect(read().saved, 1);
    container.dispose();
  });

  testWidgets('stop closes the session with distance and average dB', (
    tester,
  ) async {
    await controller().start();
    await tester.pump();
    emitAudio(50);
    emitFix(5, lat: 40.0);
    await elapse(tester, kLogInterval);
    emitFix(5, lat: 40.001);
    await elapse(tester, kLogInterval);
    expect(read().saved, 2);
    final id = read().sessionId!;

    final closed = await tester.runAsync(() => controller().stop());

    expect(closed, isNotNull);
    expect(closed!.id, id);
    expect(closed.endedAt, now);
    expect(closed.distanceMeters, closeTo(111.2, 1));
    expect(closed.avgDb, closeTo(50, 0.01));
    expect(read().status, WalkStatus.idle);
    expect(read().sessionId, isNull);
    expect(read().saved, 2);
  });
  test('denied microphone permission ends in the error state', () async {
    container.dispose();
    container = makeContainer(permissionsGranted: false);
    await controller().start();
    expect(read().status, WalkStatus.error);
    expect(read().error, WalkError.permissionDenied);
    expect(read().sessionId, isNull);
  });
}
