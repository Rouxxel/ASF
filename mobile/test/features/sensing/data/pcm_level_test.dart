import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/services/permission_service.dart';
import 'package:mobile/features/sensing/data/audio_level_service.dart';
import 'package:mobile/features/sensing/data/audio_providers.dart';
import 'package:mobile/features/sensing/data/pcm_source.dart';
import 'package:mobile/features/sensing/domain/rolling_db_window.dart';
import 'package:mobile/features/settings/data/settings_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class GrantedPermissions implements PermissionService {
  @override
  Future<bool> isGranted(AppPermission permission) async => true;

  @override
  Future<bool> request(AppPermission permission) async => true;

  @override
  Future<bool> openSettings() async => true;
}

class ListSource implements AudioLevelSource {
  final StreamController<DbSample> controller = StreamController<DbSample>();

  @override
  Stream<DbSample> samples() => controller.stream;
}

/// Source that opens a new stream on every start.
class RestartableSource implements AudioLevelSource {
  StreamController<DbSample> controller = StreamController<DbSample>();

  @override
  Stream<DbSample> samples() {
    controller = StreamController<DbSample>();
    return controller.stream;
  }
}

/// Fake platform sample stream. Its cancel can be made to never complete,
/// like the microphone plugin on some Android devices.
class FakePlatform {
  FakePlatform({this.hangOnCancel = false});

  final bool hangOnCancel;
  StreamController<List<double>>? controller;
  int opens = 0;
  int cancels = 0;

  Stream<List<double>> open() {
    opens++;
    final c = StreamController<List<double>>(
      onCancel: () {
        cancels++;
        return hangOnCancel ? Completer<void>().future : null;
      },
    );
    controller = c;
    return c.stream;
  }
}

List<double> sine(int length, {double amplitude = 1}) =>
    List.generate(length, (i) => amplitude * math.sin(2 * math.pi * i / 16));

/// The `noise_meter` 6.0.0 `meanDecibel` formula, written out independently.
double noiseMeterMeanDb(List<double> volumes) {
  final sorted = [...volumes]..sort();
  final mean = 0.5 * (sorted.first.abs() + sorted.last.abs());
  return 20 * math.log(math.pow(2, 15) * mean) * math.log10e;
}

void main() {
  final t0 = DateTime(2025, 1, 1, 12);

  group('frameDb', () {
    test('a full-scale sine frame is 20 * log10(2^15) dB', () {
      final frame = sine(1024);
      expect(frame.reduce(math.min), -1);
      expect(frame.reduce(math.max), 1);

      final db = frameDb(frame)!;

      expect(db, closeTo(90.30899869919435, 1e-9));
      expect(db, closeTo(20 * math.log(32768) / math.ln10, 1e-9));
      expect(db, noiseMeterMeanDb(frame));
    });

    test('a silent frame is negative infinity', () {
      expect(frameDb(List.filled(1024, 0.0)), double.negativeInfinity);
    });

    test('an empty frame has no level', () {
      expect(frameDb(const []), isNull);
    });

    test('uses the mean of |min| and |max| like noise_meter', () {
      final frame = [0.1, -0.25, 0.5, 0.0, -0.1];

      final db = frameDb(frame)!;

      expect(db, closeTo(20 * math.log(32768 * 0.375) / math.ln10, 1e-9));
      expect(db, noiseMeterMeanDb(frame));
    });

    test('a half-amplitude sine is about 6.02 dB below full scale', () {
      final full = frameDb(sine(1024))!;
      final half = frameDb(sine(1024, amplitude: 0.5))!;

      expect(full - half, closeTo(20 * math.log(2) / math.ln10, 1e-9));
    });

    test('does not reorder the shared frame', () {
      final frame = [0.3, -0.2, 0.1];

      frameDb(frame);

      expect(frame, [0.3, -0.2, 0.1]);
    });
  });

  group('calibration offset', () {
    Future<List<DbStats>> run(double offset, List<double> levels) async {
      final source = ListSource();
      final service = AudioLevelService(
        source: source,
        permissions: GrantedPermissions(),
        calibrationOffsetDb: offset,
      );
      final emitted = <DbStats>[];
      service.stats.listen(emitted.add);
      await service.start();
      for (var i = 0; i < levels.length; i++) {
        source.controller.add(
          DbSample(
            timestamp: t0.add(Duration(milliseconds: 150 * i)),
            db: levels[i],
          ),
        );
      }
      await pumpEventQueue();
      await service.dispose();
      return emitted;
    }

    test('a +3 dB offset adds exactly 3 dB to every emitted value', () async {
      const levels = [42.0, 55.5, 61.25, 48.0, 70.0];
      final base = await run(0, levels);
      final shifted = await run(3, levels);

      expect(base, hasLength(levels.length));
      expect(shifted, hasLength(levels.length));
      for (var i = 0; i < levels.length; i++) {
        expect(shifted[i].leq - base[i].leq, closeTo(3, 1e-9));
        expect(shifted[i].min - base[i].min, closeTo(3, 1e-9));
        expect(shifted[i].max - base[i].max, closeTo(3, 1e-9));
      }
      expect(shifted.first.leq, closeTo(45, 1e-9));
    });

    test('changing the offset applies to new samples only', () async {
      final source = ListSource();
      final service = AudioLevelService(
        source: source,
        permissions: GrantedPermissions(),
      );
      final emitted = <DbStats>[];
      service.stats.listen(emitted.add);
      await service.start();

      source.controller.add(DbSample(timestamp: t0, db: 50));
      await pumpEventQueue();
      service.calibrationOffsetDb = -2.5;
      source.controller.add(
        DbSample(timestamp: t0.add(const Duration(seconds: 1)), db: 50),
      );
      await pumpEventQueue();

      expect(emitted.last.max, 50);
      expect(emitted.last.min, 47.5);
      await service.dispose();
    });
  });

  group('PcmFrameSource', () {
    test('capture emits frames on its stream and the shared stream', () async {
      final platform = FakePlatform();
      final source = PcmFrameSource(
        open: platform.open,
        clock: () => t0,
        requestedSampleRate: 48000,
      );
      final shared = <PcmFrame>[];
      source.frames.listen(shared.add);
      await pumpEventQueue();
      expect(platform.opens, 0, reason: 'listening to frames is passive');

      final captured = <PcmFrame>[];
      final sub = source.capture().listen(captured.add);
      platform.controller!.add([0.5, -0.5]);
      platform.controller!.add(const []);
      await pumpEventQueue();

      expect(platform.opens, 1);
      expect(captured, hasLength(1));
      expect(shared, hasLength(1));
      expect(identical(captured.single, shared.single), isTrue);
      expect(captured.single.samples, [0.5, -0.5]);
      expect(captured.single.sampleRate, 48000);
      expect(captured.single.timestamp, t0);

      await sub.cancel();
      expect(platform.cancels, 1);
      await source.dispose();
    });

    test('uses the actual sample rate once the platform reports it', () async {
      final platform = FakePlatform();
      final source = PcmFrameSource(
        open: platform.open,
        actualSampleRate: () async => 16000,
      );
      final captured = <PcmFrame>[];
      final sub = source.capture().listen(captured.add);
      platform.controller!.add([0.1]);
      await pumpEventQueue();
      platform.controller!.add([0.2]);
      await pumpEventQueue();

      expect(captured.first.sampleRate, PcmFrameSource.defaultSampleRate);
      expect(captured.last.sampleRate, 16000);
      expect(source.sampleRate, 16000);
      await sub.cancel();
      await source.dispose();
    });

    test('stopping does not wait for a hanging platform cancel', () async {
      final platform = FakePlatform(hangOnCancel: true);
      final service = AudioLevelService(
        source: PcmAudioLevelSource(PcmFrameSource(open: platform.open)),
        permissions: GrantedPermissions(),
      );
      await service.start();

      await service.stop().timeout(const Duration(seconds: 1));

      expect(platform.cancels, 1);
      expect(service.isRunning, isFalse);
      await service.dispose();
    });

    test('frames become dB samples through the level service', () async {
      final platform = FakePlatform();
      final service = AudioLevelService(
        source: PcmAudioLevelSource(
          PcmFrameSource(open: platform.open, clock: () => t0),
        ),
        permissions: GrantedPermissions(),
        calibrationOffsetDb: 3,
      );
      final emitted = <DbStats>[];
      service.stats.listen(emitted.add);
      await service.start();

      platform.controller!.add(sine(1024));
      platform.controller!.add(List.filled(1024, 0.0));
      await pumpEventQueue();

      // The silent frame (-inf dB) is ignored by the rolling window, so the
      // stats emitted for it are unchanged.
      expect(emitted, hasLength(2));
      for (final stats in emitted) {
        expect(stats.leq, closeTo(93.30899869919435, 1e-9));
        expect(stats.min, closeTo(93.30899869919435, 1e-9));
      }
      await service.dispose();
    });
  });

  group('NOW level', () {
    double tenLog10(double x) => 10 * math.log(x) / math.ln10;

    test('NOW weighting: seeds, then follows the 50 ms formula', () {
      expect(kNowTimeConstant, const Duration(milliseconds: 50));
      final meter = FastLevelMeter();
      expect(meter.level, isNull);
      expect(meter.add(t0, 60), closeTo(60, 1e-9));

      final next = meter.add(
        t0.add(const Duration(milliseconds: 50)),
        80,
        duration: const Duration(milliseconds: 25),
      );
      final decay = math.exp(-0.025 / 0.050);
      expect(next, closeTo(tenLog10(1e6 * decay + 1e8 * (1 - decay)), 1e-9));

      meter.reset();
      expect(meter.level, isNull);
      expect(meter.add(t0, double.negativeInfinity), double.negativeInfinity);
    });

    test('after a snap NOW drops at least 40 dB from its peak within 0.5 s '
        'while LEQ stays elevated', () async {
      final source = ListSource();
      final service = AudioLevelService(
        source: source,
        permissions: GrantedPermissions(),
      );
      final now = <double?>[];
      final stats = <DbStats>[];
      service.nowDb.listen(now.add);
      service.stats.listen(stats.add);
      await service.start();

      const frame = Duration(milliseconds: 50);
      var t = t0;
      void add(double db) {
        t = t.add(frame);
        source.controller.add(DbSample(timestamp: t, db: db));
      }

      for (var i = 0; i < 20; i++) {
        add(40);
      }
      add(90);
      final snapAt = t;
      for (var i = 0; i < 10; i++) {
        add(double.negativeInfinity);
      }
      await pumpEventQueue();

      expect(now, hasLength(31));
      expect(now[19], closeTo(40, 1e-9));
      final peak = now[20]!;
      expect(peak, greaterThan(80));
      final after = now.last!;
      expect(t.difference(snapAt), const Duration(milliseconds: 500));
      expect(peak - after, greaterThanOrEqualTo(40));
      // 0.5 s of silence is 10 time constants: 10 * log10(e^-10) = -43.43 dB.
      expect(peak - after, closeTo(10 * 10 / math.ln10, 1e-9));
      expect(stats.last.leq, greaterThan(70));
      await service.dispose();
    });

    test('uses the frame length when frames share a timestamp', () async {
      final platform = FakePlatform();
      final service = AudioLevelService(
        source: PcmAudioLevelSource(
          PcmFrameSource(
            open: platform.open,
            clock: () => t0,
            requestedSampleRate: 16000,
          ),
        ),
        permissions: GrantedPermissions(),
      );
      final now = <double?>[];
      service.nowDb.listen(now.add);
      await service.start();

      // 800 samples at 16 kHz are 50 ms each.
      platform.controller!.add(sine(800));
      for (var i = 0; i < 10; i++) {
        platform.controller!.add(List.filled(800, 0.0));
      }
      await pumpEventQueue();

      expect(now.first, closeTo(90.30899869919435, 1e-9));
      expect(now.first! - now.last!, closeTo(10 * 10 / math.ln10, 1e-9));
      await service.dispose();
    });

    test('the calibration offset applies to NOW', () async {
      Future<List<double?>> run(double offset) async {
        final source = ListSource();
        final service = AudioLevelService(
          source: source,
          permissions: GrantedPermissions(),
          calibrationOffsetDb: offset,
        );
        final now = <double?>[];
        service.nowDb.listen(now.add);
        await service.start();
        const levels = [42.0, 70.0, 55.0, 48.0];
        for (var i = 0; i < levels.length; i++) {
          source.controller.add(
            DbSample(
              timestamp: t0.add(Duration(milliseconds: 40 * i)),
              db: levels[i],
            ),
          );
        }
        await pumpEventQueue();
        await service.dispose();
        return now;
      }

      final base = await run(0);
      final shifted = await run(3);
      // Four levels, then null when dispose stops measuring.
      expect(base, hasLength(5));
      expect(base.last, isNull);
      for (var i = 0; i < 4; i++) {
        expect(shifted[i]! - base[i]!, closeTo(3, 1e-9));
      }
      expect(shifted.first, closeTo(45, 1e-9));
    });

    test('stop emits null and the next start begins fresh', () async {
      final source = RestartableSource();
      final service = AudioLevelService(
        source: source,
        permissions: GrantedPermissions(),
      );
      final now = <double?>[];
      service.nowDb.listen(now.add);
      await service.start();
      source.controller.add(DbSample(timestamp: t0, db: 90));
      await pumpEventQueue();
      await service.stop();
      expect(now, [90, null]);

      await service.start();
      source.controller.add(
        DbSample(timestamp: t0.add(const Duration(milliseconds: 40)), db: 50),
      );
      await pumpEventQueue();
      expect(now.last, closeTo(50, 1e-9));
      await service.dispose();
    });

    test('throttleNowDb drops levels inside the interval', () async {
      final passed = await throttleNowDb(
        Stream.fromIterable([50.0, 60.0, 70.0, null, 80.0, 90.0]),
        const Duration(hours: 1),
      ).toList();
      expect(passed, [50.0, null, 80.0]);

      final all = await throttleNowDb(
        Stream.fromIterable([50.0, 60.0]),
        Duration.zero,
      ).toList();
      expect(all, [50.0, 60.0]);
    });

    test('liveNowDbProvider follows the service stream', () async {
      final source = ListSource();
      final service = AudioLevelService(
        source: source,
        permissions: GrantedPermissions(),
      );
      final c = ProviderContainer(
        overrides: [
          audioLevelServiceProvider.overrideWithValue(service),
          liveNowUpdateIntervalProvider.overrideWithValue(Duration.zero),
        ],
      );
      addTearDown(c.dispose);
      final values = <double?>[];
      c.listen(
        liveNowDbProvider,
        (_, next) => next.whenData(values.add),
        fireImmediately: true,
      );
      await service.start();
      source.controller.add(DbSample(timestamp: t0, db: 64));
      await pumpEventQueue();
      await service.stop();
      await pumpEventQueue();

      expect(values, [64, null]);
      await service.dispose();
    });
  });

  group('audioLevelServiceProvider', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    ProviderContainer container() {
      final platform = FakePlatform();
      final c = ProviderContainer(
        overrides: [
          pcmFrameSourceProvider.overrideWithValue(
            PcmFrameSource(open: platform.open),
          ),
          permissionServiceProvider.overrideWithValue(GrantedPermissions()),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('uses 0 dB while the setting loads, then the saved offset', () async {
      SharedPreferences.setMockInitialValues({
        SettingsRepository.micCalibrationOffsetKey: 3.0,
      });
      final c = container();

      final service = c.read(audioLevelServiceProvider);
      expect(service.calibrationOffsetDb, 0);

      await c.read(micCalibrationOffsetProvider.future);
      expect(service.calibrationOffsetDb, 3);

      await c.read(micCalibrationOffsetProvider.notifier).setOffset(-1.5);
      expect(service.calibrationOffsetDb, -1.5);
    });
  });
}
