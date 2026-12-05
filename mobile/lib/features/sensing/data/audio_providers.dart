import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/permission_service.dart';
import 'audio_level_service.dart';

/// Source of raw dB samples. Override in tests with a fake.
final audioLevelSourceProvider = Provider<AudioLevelSource>(
  (ref) => NoiseMeterAudioLevelSource(),
);

/// Microphone level service. Stopped and closed when the provider is disposed.
final audioLevelServiceProvider = Provider<AudioLevelService>((ref) {
  final service = AudioLevelService(
    source: ref.watch(audioLevelSourceProvider),
    permissions: ref.watch(permissionServiceProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});
