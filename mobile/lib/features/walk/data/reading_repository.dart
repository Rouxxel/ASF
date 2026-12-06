import 'dart:math' as math;

import 'package:drift/drift.dart' as drift;

import '../../../core/db/app_database.dart' as db;
import '../../sensing/domain/paired_reading.dart';

/// Energy (logarithmic) average of [levels] in dB; null when empty.
double? energyAverageDb(List<double> levels) {
  if (levels.isEmpty) return null;
  var sum = 0.0;
  for (final l in levels) {
    sum += math.pow(10, l / 10);
  }
  return 10 * (math.log(sum / levels.length) / math.ln10);
}

/// Stores and queries paired dB + GPS readings.
class ReadingRepository {
  ReadingRepository(this._db);

  final db.AppDatabase _db;

  /// Inserts [reading], linked to [sessionId] when given. Returns the new id.
  Future<int> insert(PairedReading reading, {int? sessionId}) {
    return _db
        .into(_db.soundReadings)
        .insert(
          db.SoundReadingsCompanion.insert(
            sessionId: drift.Value(sessionId),
            latitude: reading.lat,
            longitude: reading.lon,
            accuracyM: reading.accuracyM,
            dbAvg: reading.dbAvg,
            dbMin: reading.dbMin,
            dbMax: reading.dbMax,
            recordedAt: reading.recordedAt,
            nowDb: drift.Value(reading.nowDb),
          ),
        );
  }

  /// Readings of one session, oldest first.
  Future<List<db.SoundReading>> forSession(int sessionId) {
    return (_db.select(_db.soundReadings)
          ..where((t) => t.sessionId.equals(sessionId))
          ..orderBy([
            (t) => drift.OrderingTerm.asc(t.recordedAt),
            (t) => drift.OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  /// Emits matching readings (oldest first) whenever the table changes.
  ///
  /// All filters are optional and inclusive: [from]/[to] bound `recordedAt`;
  /// the four bounds restrict the position to a bounding box.
  Stream<List<db.SoundReading>> watchReadings({
    DateTime? from,
    DateTime? to,
    double? minLat,
    double? maxLat,
    double? minLng,
    double? maxLng,
  }) {
    final query = _db.select(_db.soundReadings)
      ..where((t) {
        final conds = <drift.Expression<bool>>[
          if (from != null) t.recordedAt.isBiggerOrEqualValue(from),
          if (to != null) t.recordedAt.isSmallerOrEqualValue(to),
          if (minLat != null) t.latitude.isBiggerOrEqualValue(minLat),
          if (maxLat != null) t.latitude.isSmallerOrEqualValue(maxLat),
          if (minLng != null) t.longitude.isBiggerOrEqualValue(minLng),
          if (maxLng != null) t.longitude.isSmallerOrEqualValue(maxLng),
        ];
        return conds.isEmpty
            ? const drift.Constant(true)
            : conds.reduce((a, b) => a & b);
      })
      ..orderBy([
        (t) => drift.OrderingTerm.asc(t.recordedAt),
        (t) => drift.OrderingTerm.asc(t.id),
      ]);
    return query.watch();
  }
}
