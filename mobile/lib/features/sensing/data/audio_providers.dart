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
