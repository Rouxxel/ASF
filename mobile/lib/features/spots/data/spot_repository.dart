import 'dart:io';

import 'package:drift/drift.dart' as drift;

import '../../../core/db/app_database.dart' as db;
import '../../../core/services/app_paths.dart';
import '../domain/spot.dart';
import '../domain/spot_tag.dart';

/// Stores spots and removes their files when they are deleted.
class SpotRepository {
  SpotRepository(this._db, this._paths);

  final db.AppDatabase _db;
  final AppPaths _paths;

  /// Inserts [spot] (any `id` is ignored) and returns it with its new id.
  Future<Spot> create(Spot spot) async {
    final id = await _db.into(_db.spots).insert(_toCompanion(spot));
    return (await getById(id))!;
  }

  /// Overwrites the stored spot with the same id. Throws [ArgumentError] if
  /// [spot] has no id or does not exist.
  Future<void> update(Spot spot) async {
    final id = spot.id;
    if (id == null) {
      throw ArgumentError.value(spot, 'spot', 'Spot has no id');
    }
    final rows = await (_db.update(
      _db.spots,
    )..where((t) => t.id.equals(id))).write(_toCompanion(spot, withId: false));
    if (rows == 0) {
      throw ArgumentError.value(id, 'spot', 'No spot with this id');
    }
  }

  /// Deletes the spot row (waypoints cascade), then its photo and GLB files.
  Future<void> delete(int id) async {
    final existing = await getById(id);
    if (existing == null) return;
    await (_db.delete(_db.spots)..where((t) => t.id.equals(id))).go();
    for (final path in [existing.photoPath, existing.glbPath]) {
      if (path == null) continue;
      final file = File(_paths.toAbsolute(path));
      if (await file.exists()) await file.delete();
    }
  }

  Future<Spot?> getById(int id) async {
    final row = await (_db.select(
      _db.spots,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _fromRow(row);
  }

  /// Emits all spots, newest first, whenever the table changes.
  Stream<List<Spot>> watchAll() {
    final query = _db.select(_db.spots)
      ..orderBy([
        (t) => drift.OrderingTerm.desc(t.createdAt),
        (t) => drift.OrderingTerm.desc(t.id),
      ]);
    return query.watch().map((rows) => rows.map(_fromRow).toList());
  }

  db.SpotsCompanion _toCompanion(Spot s, {bool withId = false}) {
    return db.SpotsCompanion(
      id: withId && s.id != null
          ? drift.Value(s.id!)
          : const drift.Value.absent(),
      title: drift.Value(s.title),
      tag: drift.Value(s.tag?.label),
      notes: drift.Value(s.notes),
      latitude: drift.Value(s.latitude),
      longitude: drift.Value(s.longitude),
      headingDeg: drift.Value(s.headingDeg),
      dbAvg: drift.Value(s.dbAvg),
      photoPath: drift.Value(s.photoPath),
      glbPath: drift.Value(s.glbPath),
      glbSizeBytes: drift.Value(s.glbSizeBytes),
      createdAt: drift.Value(s.createdAt),
    );
  }

  Spot _fromRow(db.Spot r) => Spot(
    id: r.id,
    title: r.title,
    tag: SpotTag.parse(r.tag),
    notes: r.notes,
    latitude: r.latitude,
    longitude: r.longitude,
    headingDeg: r.headingDeg,
    dbAvg: r.dbAvg,
    photoPath: r.photoPath,
    glbPath: r.glbPath,
    glbSizeBytes: r.glbSizeBytes,
    createdAt: r.createdAt,
  );
}
