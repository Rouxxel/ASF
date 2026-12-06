import 'dart:async';
import 'dart:math' as math;

import '../../../core/services/permission_service.dart';
import '../domain/rolling_db_window.dart';
import 'pcm_source.dart';

/// A single timestamped sound level in dB.
class DbSample {
  const DbSample({required this.timestamp, required this.db, this.duration});

  final DateTime timestamp;
  final double db;

  /// Length of audio the level was measured over (samples / sample rate), or
  /// null when unknown. [FastLevelMeter] then uses the time since the
  /// previous sample.
  final Duration? duration;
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
        : [
            DbSample(
              timestamp: frame.timestamp,
              db: db,
              duration: frame.sampleRate > 0
                  ? Duration(
                      microseconds:
                          frame.samples.length *
                          Duration.microsecondsPerSecond ~/
                          frame.sampleRate,
                    )
                  : null,
            ),
          ];
  });
}

/// Time constant of the NOW level: a responsive display weighting, faster
/// than the standard 125 ms sound-level-meter "Fast" weighting.
///
/// Chosen so a short loud sound clears within about half a second: 0.5 s of
/// silence lowers the level by about 43 dB (10 time constants), enough for a
/// finger snap peaking at 85 dB to drop back to a 40 dB room. Fast (125 ms)
/// only decays about 17 dB per 0.5 s and would take about 1.3 s. Microphone
/// frames are already about 145 ms long, so this is close to per-frame.
const Duration kNowTimeConstant = Duration(milliseconds: 50);

/// Instant sound level with an exponential time weighting: an exponential
/// average of energy with a [timeConstant] of [kNowTimeConstant] by default,
/// so the level rises and falls quickly.
///
/// For each level `L` over `dt` seconds the mean-square energy becomes
/// `e = e * exp(-dt / tau) + 10^(L / 10) * (1 - exp(-dt / tau))` and the level
/// is `10 * log10(e)`. A silent level (negative infinity) adds no energy. The
/// first level after [reset] seeds the energy directly. Display-only: nothing
/// is stored.
class FastLevelMeter {
  FastLevelMeter({this.timeConstant = kNowTimeConstant});

  /// Exponential averaging time constant.
  final Duration timeConstant;

  double _energy = 0;
  DateTime? _last;

  /// Current level in dB, or negative infinity when no energy was measured
  /// yet. Null before the first level after [reset].
  double? get level =>
      _last == null ? null : 10 * math.log(_energy) * math.log10e;

  /// Adds [db] measured at [timestamp] over [duration] (when known, else the
  /// time since the previous level) and returns the new [level].
  double add(DateTime timestamp, double db, {Duration? duration}) {
    final energy = db.isFinite ? math.pow(10, db / 10).toDouble() : 0.0;
    final last = _last;
    if (last == null) {
      _energy = energy;
    } else {
      final dt = duration ?? timestamp.difference(last);
      final micros = math.max(0, dt.inMicroseconds);
      final decay = math.exp(-micros / timeConstant.inMicroseconds);
      _energy = _energy * decay + energy * (1 - decay);
    }
    _last = timestamp;
    return level!;
  }

  /// Forgets the averaged energy; the next level starts fresh.
  void reset() {
    _energy = 0;
    _last = null;
  }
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
  final StreamController<double?> _nowController =
      StreamController<double?>.broadcast();
  final FastLevelMeter _now = FastLevelMeter();
  StreamSubscription<DbSample>? _subscription;
  bool _starting = false;

  /// Windowed Leq/min/max, emitted once per incoming sample while running.
  Stream<DbStats> get stats => _statsController.stream;

  /// Instant calibrated level in dB with a fast time weighting
  /// ([FastLevelMeter], [kNowTimeConstant]), emitted once per incoming sample while running and
  /// null when measurement stops. Negative infinity means no sound energy
  /// yet. Display-only: walks and pins keep using [stats].
  Stream<double?> get nowDb => _nowController.stream;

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
      _now.reset();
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
    final db = sample.db + calibrationOffsetDb;
    _window.add(sample.timestamp, db);
    final current = _window.stats();
    if (current != null && !_statsController.isClosed) {
      _statsController.add(current);
    }
    final now = _now.add(sample.timestamp, db, duration: sample.duration);
    if (!_nowController.isClosed) _nowController.add(now);
  }

  void _onError(Object error, StackTrace stackTrace) {
    if (!_statsController.isClosed) {
      _statsController.addError(error, stackTrace);
    }
  }

  /// Cancels the source subscription and drops buffered samples. [nowDb]
  /// emits null before the cancel is awaited.
  Future<void> stop() async {
    final subscription = _subscription;
    _subscription = null;
    _now.reset();
    if (subscription != null && !_nowController.isClosed) {
      _nowController.add(null);
    }
    await subscription?.cancel();
    _window.clear();
  }

  /// Stops measuring and closes [stats] and [nowDb]. The service cannot be
  /// reused.
  Future<void> dispose() async {
    await stop();
    await _statsController.close();
    await _nowController.close();
  }
}
