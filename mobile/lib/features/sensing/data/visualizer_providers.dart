import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/band_levels.dart';
import '../domain/rolling_db_window.dart';
import 'audio_providers.dart';
import 'pcm_source.dart';

/// Minimum time between two visualizer state updates (about 30 per second).
///
/// Override with [Duration.zero] in tests so every input updates the state.
final visualizerUpdateIntervalProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 33),
);

/// Live spectrum for the LED visualizer: [BandAnalyzer.bandCount] band levels
/// in 0..1, lowest frequency first.
///
/// Listens to the shared [PcmFrameSource.frames] and never opens the
/// microphone itself, so it stays at zero until a walk starts measuring.
/// Frames are cut into [BandAnalyzer.blockSize]-sample blocks; leftover
/// samples carry over to the next frame. When several blocks complete between
/// two updates, each band shows its loudest value. Display-only: nothing is
/// stored.
final spectrumBandsProvider =
    NotifierProvider.autoDispose<SpectrumBandsNotifier, List<double>>(
      SpectrumBandsNotifier.new,
    );

/// Number of values kept by [levelHistoryProvider].
const int levelHistoryLength = 24;

/// dB shown as an empty level-history column.
const double levelHistoryMinDb = 30;

/// dB shown as a full level-history column.
const double levelHistoryMaxDb = 100;

/// Maps a dB value linearly from [levelHistoryMinDb]..[levelHistoryMaxDb] to
/// 0..1, clamped. NaN gives 0.
double normalizeLevelHistoryDb(double db) {
  if (db.isNaN) return 0;
  return ((db - levelHistoryMinDb) / (levelHistoryMaxDb - levelHistoryMinDb))
      .clamp(0.0, 1.0);
}

/// Fixed-length history of normalized levels, oldest first and newest last.
///
/// Starts filled with zeros so it always holds exactly [length] values.
class LevelHistory {
  LevelHistory({this.length = levelHistoryLength})
    : _values = List<double>.filled(length, 0, growable: true) {
    if (length < 1) {
      throw ArgumentError.value(length, 'length', 'must be at least 1');
    }
  }

  final int length;
  final List<double> _values;

  /// Unmodifiable snapshot of the current values, newest last.
  List<double> get values => List.unmodifiable(_values);

  /// Appends [value] and drops the oldest value.
  void add(double value) {
    _values
      ..removeAt(0)
      ..add(value);
  }
}

/// Level history for the LED visualizer: the last [levelHistoryLength]
/// windowed Leq values from the audio service, normalized with
/// [normalizeLevelHistoryDb], newest last.
///
/// Starts as all zeros. Only reads the service's stats stream; it does not
/// start measurement. At most one value is added per
/// [visualizerUpdateIntervalProvider] interval. Display-only: nothing is
/// stored.
final levelHistoryProvider =
    NotifierProvider.autoDispose<LevelHistoryNotifier, List<double>>(
      LevelHistoryNotifier.new,
    );

/// Notifier behind [spectrumBandsProvider].
class SpectrumBandsNotifier extends Notifier<List<double>> {
  final BandAnalyzer _analyzer = BandAnalyzer();
  final Float64List _block = Float64List(BandAnalyzer.blockSize);
  int _filled = 0;
  Float64List? _pending;
  _Throttle _throttle = _Throttle(Duration.zero);

  @override
  List<double> build() {
    _filled = 0;
    _pending = null;
    _throttle = _Throttle(ref.watch(visualizerUpdateIntervalProvider));
    final subscription = ref
        .watch(pcmFrameSourceProvider)
        .frames
        .listen(_onFrame, onError: (Object _) {});
    ref.onDispose(subscription.cancel);
    return List.unmodifiable(List<double>.filled(BandAnalyzer.bandCount, 0));
  }

  void _onFrame(PcmFrame frame) {
    final samples = frame.samples;
    var offset = 0;
    while (offset < samples.length) {
      final take = math.min(
        BandAnalyzer.blockSize - _filled,
        samples.length - offset,
      );
      _block.setRange(_filled, _filled + take, samples, offset);
      _filled += take;
      offset += take;
      if (_filled == BandAnalyzer.blockSize) {
        _filled = 0;
        _merge(_analyzer.analyze(_block, frame.sampleRate));
      }
    }
    final pending = _pending;
    if (pending != null && _throttle.tryPass()) {
      _pending = null;
      state = List.unmodifiable(pending);
    }
  }

  void _merge(Float64List levels) {
    final pending = _pending;
    if (pending == null) {
      _pending = levels;
      return;
    }
    for (var i = 0; i < pending.length; i++) {
      if (levels[i] > pending[i]) pending[i] = levels[i];
    }
  }
}

/// Notifier behind [levelHistoryProvider].
class LevelHistoryNotifier extends Notifier<List<double>> {
  LevelHistory _history = LevelHistory();
  _Throttle _throttle = _Throttle(Duration.zero);

  @override
  List<double> build() {
    _history = LevelHistory();
    _throttle = _Throttle(ref.watch(visualizerUpdateIntervalProvider));
    final subscription = ref
        .watch(audioLevelServiceProvider)
        .stats
        .listen(_onStats, onError: (Object _) {});
    ref.onDispose(subscription.cancel);
    return _history.values;
  }

  void _onStats(DbStats stats) {
    if (!_throttle.tryPass()) return;
    _history.add(normalizeLevelHistoryDb(stats.leq));
    state = _history.values;
  }
}

/// Lets an event through at most once per [interval].
class _Throttle {
  _Throttle(this.interval);

  final Duration interval;
  final Stopwatch _sinceLast = Stopwatch();

  bool tryPass() {
    if (_sinceLast.isRunning && _sinceLast.elapsed < interval) return false;
    _sinceLast
      ..reset()
      ..start();
    return true;
  }
}
