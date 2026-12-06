/// A GPS fix paired with the dB metrics sampled at the same moment.
class PairedReading {
  const PairedReading({
    required this.lat,
    required this.lon,
    required this.accuracyM,
    required this.dbAvg,
    required this.dbMin,
    required this.dbMax,
    required this.recordedAt,
    this.nowDb,
  });

  final double lat;
  final double lon;
  final double accuracyM;
  final double dbAvg;
  final double dbMin;
  final double dbMax;
  final DateTime recordedAt;

  /// Instant (fast-weighted) calibrated level at [recordedAt]; null when no
  /// finite level was available.
  final double? nowDb;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PairedReading &&
          other.lat == lat &&
          other.lon == lon &&
          other.accuracyM == accuracyM &&
          other.dbAvg == dbAvg &&
          other.dbMin == dbMin &&
          other.dbMax == dbMax &&
          other.recordedAt == recordedAt &&
          other.nowDb == nowDb;

  @override
  int get hashCode =>
      Object.hash(lat, lon, accuracyM, dbAvg, dbMin, dbMax, recordedAt, nowDb);

  @override
  String toString() =>
      'PairedReading(lat: $lat, lon: $lon, accuracyM: $accuracyM, '
      'dbAvg: $dbAvg, dbMin: $dbMin, dbMax: $dbMax, recordedAt: $recordedAt, '
      'nowDb: $nowDb)';
}
