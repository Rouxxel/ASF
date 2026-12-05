import 'dart:collection';
import 'dart:math' as math;

/// Summary of the dB samples currently inside a [RollingDbWindow].
class DbStats {
  const DbStats({required this.leq, required this.min, required this.max});

  /// Energy-averaged level: `10 * log10(mean(10^(L / 10)))`.
  final double leq;
  final double min;
  final double max;

  @override
  bool operator ==(Object other) =>
      other is DbStats &&
      other.leq == leq &&
      other.min == min &&
      other.max == max;

  @override
  int get hashCode => Object.hash(leq, min, max);

  @override
  String toString() => 'DbStats(leq: $leq, min: $min, max: $max)';
}

/// Keeps timestamped dB samples for a short, configurable time window and
/// reports Leq, min and max over them.
///
/// A sample is inside the window when its timestamp is later than
/// `reference - window`, where the reference is the newest sample time, or the
/// `now` passed to [stats].
class RollingDbWindow {
  RollingDbWindow({this.window = defaultWindow}) {
    if (window < minWindow || window > maxWindow) {
      throw ArgumentError.value(
        window,
        'window',
        'must be between $minWindow and $maxWindow',
      );
    }
  }

  static const Duration defaultWindow = Duration(seconds: 4);
  static const Duration minWindow = Duration(seconds: 3);
  static const Duration maxWindow = Duration(seconds: 5);

  final Duration window;
  final Queue<({DateTime at, double db})> _samples = Queue();

  /// Number of samples currently held.
  int get length => _samples.length;

  /// Adds a sample and evicts samples that fell out of the window.
  ///
  /// Samples are expected in chronological order. A sample older than the
  /// newest one already held is ignored.
  void add(DateTime timestamp, double db) {
    if (db.isNaN || db.isInfinite) return;
    if (_samples.isNotEmpty && timestamp.isBefore(_samples.last.at)) return;
    _samples.addLast((at: timestamp, db: db));
    _evict(timestamp);
  }

  /// Returns statistics for the current window, or null when it is empty.
  ///
  /// Pass [now] to evict samples that aged out without a new sample arriving.
  DbStats? stats({DateTime? now}) {
    final reference = now ?? (_samples.isEmpty ? null : _samples.last.at);
    if (reference == null) return null;
    _evict(reference);
    if (_samples.isEmpty) return null;

    var energySum = 0.0;
    var minDb = double.infinity;
    var maxDb = double.negativeInfinity;
    for (final s in _samples) {
      energySum += math.pow(10, s.db / 10);
      if (s.db < minDb) minDb = s.db;
      if (s.db > maxDb) maxDb = s.db;
    }
    final leq = 10 * (math.log(energySum / _samples.length) / math.ln10);
    return DbStats(leq: leq, min: minDb, max: maxDb);
  }

  void clear() => _samples.clear();

  void _evict(DateTime reference) {
    final cutoff = reference.subtract(window);
    while (_samples.isNotEmpty && !_samples.first.at.isAfter(cutoff)) {
      _samples.removeFirst();
    }
  }
}
