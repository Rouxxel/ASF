import 'dart:async';
import 'dart:typed_data';

import 'package:audio_streamer/audio_streamer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One block of mono microphone samples.
///
/// Frames live in memory only. They are never stored or written to disk.
class PcmFrame {
  const PcmFrame({
    required this.samples,
    required this.sampleRate,
    required this.timestamp,
  });

  /// Mono samples normalized to -1..1 (16-bit PCM divided by 32767).
  ///
  /// Shared between every listener: treat it as read-only.
  final Float64List samples;

  /// Sample rate in Hz.
  final int sampleRate;

  /// Time the frame arrived in Dart.
  final DateTime timestamp;
}

/// The single shared microphone frame stream.
///
/// The microphone is open only while [capture] is listened to. That is done by
/// `AudioLevelService` after it has obtained the microphone permission. Every
/// captured frame is also published on [frames], so other consumers (for
/// example the spectrum visualizer) see the same frames without opening the
/// microphone a second time.
class PcmFrameSource {
  /// Creates a source over [open], which starts the platform sample stream
  /// when listened to and stops it when cancelled.
  ///
  /// [actualSampleRate] is queried once after the first frame of each
  /// capture; until it answers, frames carry [requestedSampleRate].
  PcmFrameSource({
    required this._open,
    this.requestedSampleRate = defaultSampleRate,
    this._actualSampleRate,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// Source backed by the `audio_streamer` plugin (16-bit mono PCM).
  factory PcmFrameSource.microphone({int sampleRate = defaultSampleRate}) {
    final streamer = AudioStreamer()..sampleRate = sampleRate;
    return PcmFrameSource(
      open: () => streamer.audioStream,
      requestedSampleRate: sampleRate,
      actualSampleRate: () => streamer.actualSampleRate,
    );
  }

  /// Sample rate requested from the platform, in Hz.
  static const int defaultSampleRate = 44100;

  final Stream<List<double>> Function() _open;
  final Future<int> Function()? _actualSampleRate;
  final DateTime Function() _clock;

  /// Sample rate requested from the platform, in Hz.
  final int requestedSampleRate;

  final StreamController<PcmFrame> _frames =
      StreamController<PcmFrame>.broadcast();
  int? _knownSampleRate;
  bool _sampleRateQueried = false;

  /// Broadcast stream of every captured frame.
  ///
  /// Listening does not open the microphone; frames arrive only while a
  /// [capture] is active.
  Stream<PcmFrame> get frames => _frames.stream;

  /// Sample rate of the frames being emitted, in Hz.
  int get sampleRate => _knownSampleRate ?? requestedSampleRate;

  /// Opens the microphone while the returned stream is listened to.
  ///
  /// Each frame is emitted on the returned stream and on [frames]. Cancelling
  /// completes immediately: the platform cancel runs in the background and is
  /// never awaited, because it can hang on some Android devices.
  Stream<PcmFrame> capture() {
    StreamSubscription<List<double>>? platform;
    late final StreamController<PcmFrame> controller;
    controller = StreamController<PcmFrame>(
      onListen: () {
        _sampleRateQueried = false;
        try {
          platform = _open().listen(
            (samples) {
              if (samples.isEmpty) return;
              final frame = PcmFrame(
                samples: Float64List.fromList(samples),
                sampleRate: sampleRate,
                timestamp: _clock(),
              );
              _querySampleRate();
              controller.add(frame);
              if (!_frames.isClosed) _frames.add(frame);
            },
            onError: controller.addError,
            onDone: controller.close,
          );
        } catch (error, stackTrace) {
          controller.addError(error, stackTrace);
        }
      },
      onCancel: () {
        final subscription = platform;
        platform = null;
        if (subscription != null) {
          unawaited(subscription.cancel().catchError((Object _) {}));
        }
      },
    );
    return controller.stream;
  }

  void _querySampleRate() {
    final query = _actualSampleRate;
    if (query == null || _sampleRateQueried) return;
    _sampleRateQueried = true;
    unawaited(
      query().then<void>((rate) {
        if (rate > 0) _knownSampleRate = rate;
      }, onError: (Object _) {}),
    );
  }

  /// Closes [frames]. Active captures must be cancelled by their listeners.
  Future<void> dispose() => _frames.close();
}

/// The shared microphone frame source. Subscribe to `.frames` to receive the
/// same frames that feed the dB meter. Override in tests with a source over a
/// fake stream.
final pcmFrameSourceProvider = Provider<PcmFrameSource>((ref) {
  final source = PcmFrameSource.microphone();
  ref.onDispose(source.dispose);
  return source;
});
