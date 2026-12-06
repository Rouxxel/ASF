import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(tables: [WalkSessions, SoundReadings, Spots, Spot3dWaypoints])
class AppDatabase extends _$AppDatabase {
  /// Opens the on-disk database in the app documents directory.
  AppDatabase() : super(_openConnection());

  /// Creates an in-memory database for tests.
  AppDatabase.memory() : super(NativeDatabase.memory());

  /// Creates a database on a custom executor.
  AppDatabase.forExecutor(super.executor);

  /// Version history:
  /// 1. Initial schema.
  /// 2. `sound_readings.now_db` (nullable REAL).
  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(soundReadings, soundReadings.nowDb);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'asf.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
