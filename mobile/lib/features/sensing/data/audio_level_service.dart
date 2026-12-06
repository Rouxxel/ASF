import 'dart:async';
import 'dart:math' as math;

import '../../../core/services/permission_service.dart';
import '../domain/rolling_db_window.dart';
import 'pcm_source.dart';

/// A single timestamped sound level in dB.
class DbSample {
  const DbSample({required this.timestamp, required this.db});

  final DateTime timestamp;
  final double db;
}

/// Full-scale amplitude used by [frameDb]: 2^15, as in `noise_meter` 6.0.0.
const double pcmMaxAmplitude = 32768;

/// Sound level of one PCM frame in dB, computed exactly like `noise_meter`
/// 6.0.0 `NoiseReading.meanDecibel` so values stay comparable with readings
/// recorded before the switch to raw frames:
///
/// `mean = (|min| + |max|) / 2`, `dB = 20 * log10(2^15 * mean)`
///
/// where min and max are the lowest and highest normalized samples. A
/// full-scale frame (min -1, max 1) gives about 90.31 dB and a silent frame
/// gives negative infinity, which the rolling window ignores. Returns null for
/// an empty frame. [samples] is not modified.
double? frameDb(List<double> samples) {
  if (samples.isEmpty) return null;
  var min = samples.first;
  var max = samples.first;
  for (final s in samples) {
    if (s < min) min = s;
    if (s > max) max = s;
  }
  final mean = 0.5 * (min.abs() + max.abs());
  return 20 * math.log(pcmMaxAmplitude * mean) * math.log10e;
}

/// Source of raw dB samples. Implemented over the shared [PcmFrameSource] on
/// device and by fakes in tests.
abstract class AudioLevelSource {
  /// Starts listening and emits samples until the subscription is cancelled.
  Stream<DbSample> samples();
}

/// [AudioLevelSource] that opens the microphone through [PcmFrameSource] and
/// turns every frame into one [DbSample] with [frameDb].
///
/// Only the computed dB values leave this class. Frames are never stored or
/// written to disk.
class PcmAudioLevelSource implements AudioLevelSource {
  PcmAudioLevelSource(this.frames);

  final PcmFrameSource frames;

  @override
  Stream<DbSample> samples() => frames.capture().expand((frame) {
    final db = frameDb(frame.samples);
    return db == null
        ? const <DbSample>[]
        : [DbSample(timestamp: frame.timestamp, db: db)];
  });
}

/// Outcome of [AudioLevelService.start].
enum AudioStartResult { started, alreadyRunning, permissionDenied, failed }

/// Starts and stops microphone measurement and exposes the level as a stream
/// of [DbStats] computed over a short rolling window.
///
/// [calibrationOffsetDb] is added to every sample before windowing. Only the
/// rolling window is held in memory and nothing is written to disk.
class AudioLevelService {
  AudioLevelService({
    required this.source,
    required this.permissions,
    Duration window = RollingDbWindow.defaultWindow,
    this.calibrationOffsetDb = 0,
  }) : _window = RollingDbWindow(window: window);

  final AudioLevelSource source;
  final PermissionService permissions;
  final RollingDbWindow _window;

  /// Offset in dB added to every incoming sample. Changes apply to new
  /// samples only.
  double calibrationOffsetDb;

  final StreamController<DbStats> _statsController =
      StreamController<DbStats>.broadcast();
  StreamSubscription<DbSample>? _subscription;
  bool _starting = false;

  /// Windowed Leq/min/max, emitted once per incoming sample while running.
  Stream<DbStats> get stats => _statsController.stream;

  bool get isRunning => _subscription != null;

  /// Requests microphone permission if needed, then starts measuring.
  Future<AudioStartResult> start() async {
    if (_subscription != null || _starting) {
      return AudioStartResult.alreadyRunning;
    }
    _starting = true;
    try {
      var granted = await permissions.isGranted(AppPermission.microphone);
      if (!granted) {
        granted = await permissions.request(AppPermission.microphone);
      }
      if (!granted) return AudioStartResult.permissionDenied;

      _window.clear();
      _subscription = source.samples().listen(
        _onSample,
        onError: _onError,
        cancelOnError: false,
      );
      return AudioStartResult.started;
    } catch (_) {
      return AudioStartResult.failed;
    } finally {
      _starting = false;
    }
  }

  void _onSample(DbSample sample) {
    _window.add(sample.timestamp, sample.db + calibrationOffsetDb);
    final current = _window.stats();
    if (current != null && !_statsController.isClosed) {
      _statsController.add(current);
    }
  }

  void _onError(Object error, StackTrace stackTrace) {
    if (!_statsController.isClosed) {
      _statsController.addError(error, stackTrace);
    }
  }

  /// Cancels the source subscription and drops buffered samples.
  Future<void> stop() async {
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
    _window.clear();
  }

  /// Stops measuring and closes [stats]. The service cannot be reused.
  Future<void> dispose() async {
    await stop();
    await _statsController.close();
  }
}
