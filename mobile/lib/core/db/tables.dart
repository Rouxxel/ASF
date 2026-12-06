import 'package:drift/drift.dart';

/// A recorded walk. Readings logged during the walk reference it.
class WalkSessions extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get endedAt => dateTime().nullable()();
  RealColumn get distanceMeters => real().withDefault(const Constant(0))();
  RealColumn get avgDb => real().nullable()();
}

/// One paired dB + GPS reading. `sessionId` is null for one-off readings.
@TableIndex(name: 'idx_sound_readings_recorded_at', columns: {#recordedAt})
@TableIndex(
  name: 'idx_sound_readings_lat_lng',
  columns: {#latitude, #longitude},
)
class SoundReadings extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get sessionId => integer().nullable().references(
    WalkSessions,
    #id,
    onDelete: KeyAction.cascade,
  )();
  RealColumn get latitude => real()();
  RealColumn get longitude => real()();
  RealColumn get accuracyM => real()();
  RealColumn get dbAvg => real()();
  RealColumn get dbMin => real()();
  RealColumn get dbMax => real()();
  DateTimeColumn get recordedAt => dateTime()();

  /// Instant (fast-weighted) calibrated level at the moment of the reading.
  /// Null for readings stored before schema version 2 and when no finite
  /// level was available. Declared last so new and migrated databases have
  /// the same column order.
  RealColumn get nowDb => real().nullable()();
}

/// A saved spot. `photoPath` and `glbPath` are relative to the app documents
/// directory.
@TableIndex(name: 'idx_spots_tag', columns: {#tag})
class Spots extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get tag => text().nullable()();
  TextColumn get notes => text().nullable()();
  RealColumn get latitude => real()();
  RealColumn get longitude => real()();
  RealColumn get headingDeg => real().nullable()();
  RealColumn get dbAvg => real().nullable()();
  TextColumn get photoPath => text().nullable()();
  TextColumn get glbPath => text().nullable()();
  IntColumn get glbSizeBytes => integer().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

/// A 3D scan waypoint belonging to a spot.
@TableIndex(name: 'idx_spot_3d_waypoints_spot_id', columns: {#spotId})
class Spot3dWaypoints extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get spotId =>
      integer().references(Spots, #id, onDelete: KeyAction.cascade)();
  RealColumn get posX => real()();
  RealColumn get posY => real()();
  RealColumn get posZ => real()();
  RealColumn get dbValue => real()();
  IntColumn get offsetMs => integer()();
}
