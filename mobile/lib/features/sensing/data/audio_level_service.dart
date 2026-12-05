import 'dart:async';

import 'package:noise_meter/noise_meter.dart';

import '../../../core/services/permission_service.dart';
import '../domain/rolling_db_window.dart';

/// A single timestamped sound level in dB.
class DbSample {
  const DbSample({required this.timestamp, required this.db});

  final DateTime timestamp;
  final double db;
}

/// Source of raw dB samples. Implemented by `noise_meter` on device and by
/// fakes in tests.
abstract class AudioLevelSource {
  /// Starts listening and emits samples until the subscription is cancelled.
  Stream<DbSample> samples();
}

/// [AudioLevelSource] backed by the `noise_meter` package.
///
/// Only the computed dB values are used. Audio buffers are never stored or
/// written to disk.
class NoiseMeterAudioLevelSource implements AudioLevelSource {
  NoiseMeterAudioLevelSource({NoiseMeter Function()? meterFactory})
    : _meterFactory = meterFactory ?? NoiseMeter.new;

  final NoiseMeter Function() _meterFactory;

  @override
  Stream<DbSample> samples() => _meterFactory().noise.map(
    (reading) => DbSample(timestamp: DateTime.now(), db: reading.meanDecibel),
  );
}

/// Outcome of [AudioLevelService.start].
enum AudioStartResult { started, alreadyRunning, permissionDenied, failed }

/// Starts and stops microphone measurement and exposes the level as a stream
/// of [DbStats] computed over a short rolling window.
///
/// Only the rolling window is held in memory and nothing is written to disk.
class AudioLevelService {
  AudioLevelService({
    required this.source,
    required this.permissions,
    Duration window = RollingDbWindow.defaultWindow,
  }) : _window = RollingDbWindow(window: window);

  final AudioLevelSource source;
  final PermissionService permissions;
  final RollingDbWindow _window;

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
    _window.add(sample.timestamp, sample.db);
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
