import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/permission_service.dart';
import '../../settings/data/settings_repository.dart';
import 'audio_level_service.dart';
import 'pcm_source.dart';

/// Source of raw dB samples, computed from the shared microphone frames.
/// Override in tests with a fake.
final audioLevelSourceProvider = Provider<AudioLevelSource>(
  (ref) => PcmAudioLevelSource(ref.watch(pcmFrameSourceProvider)),
);

/// Microphone level service. Stopped and closed when the provider is disposed.
///
/// Every sample includes the calibration offset from Settings; while the
/// setting is still loading (or failed to load) the offset is 0 dB.
final audioLevelServiceProvider = Provider<AudioLevelService>((ref) {
  final service = AudioLevelService(
    source: ref.watch(audioLevelSourceProvider),
    permissions: ref.watch(permissionServiceProvider),
  );
  ref.listen<AsyncValue<double>>(micCalibrationOffsetProvider, (_, next) {
    service.calibrationOffsetDb = next.value ?? defaultMicCalibrationOffsetDb;
  }, fireImmediately: true);
  ref.onDispose(service.dispose);
  return service;
});

/// Minimum time between two [liveNowDbProvider] updates (about 10 per
/// second). Override with [Duration.zero] in tests.
final liveNowUpdateIntervalProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 100),
);

/// Instant calibrated "Fast" level in dB from [AudioLevelService.nowDb],
/// throttled to [liveNowUpdateIntervalProvider] for the UI.
///
/// The value is null when measurement stops and negative infinity while
/// there is no sound energy; show a placeholder for both. Only reads the
/// stream: it does not start the microphone. Display-only.
final liveNowDbProvider = StreamProvider<double?>(
  (ref) => throttleNowDb(
    ref.watch(audioLevelServiceProvider).nowDb,
    ref.watch(liveNowUpdateIntervalProvider),
  ),
);

/// Passes at most one level per [interval] from [levels]; later levels in
/// the same interval are dropped. Null (measurement stopped) always passes,
/// and so does the first level after it.
Stream<double?> throttleNowDb(
  Stream<double?> levels,
  Duration interval,
) async* {
  final sinceLast = Stopwatch();
  await for (final db in levels) {
    if (db == null) {
      sinceLast
        ..stop()
        ..reset();
      yield null;
      continue;
    }
    if (sinceLast.isRunning && sinceLast.elapsed < interval) continue;
    sinceLast
      ..reset()
      ..start();
    yield db;
  }
}
