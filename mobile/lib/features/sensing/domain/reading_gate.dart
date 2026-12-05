/// Decides whether a GPS fix is accurate enough to pair with a sound reading.
class ReadingGate {
  const ReadingGate({this.maxAccuracyM = defaultMaxAccuracyM});

  /// Default horizontal accuracy limit in meters.
  static const double defaultMaxAccuracyM = 25.0;

  final double maxAccuracyM;

  /// Returns true when [accuracyM] is a finite value no greater than the limit.
  bool accept(double? accuracyM) {
    if (accuracyM == null || accuracyM.isNaN) return false;
    return accuracyM <= maxAccuracyM;
  }
}
