import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart' as db;
import '../../../core/db/database_provider.dart';
import 'reading_repository.dart';
import 'walk_repository.dart';

final walkRepositoryProvider = Provider<WalkRepository>(
  (ref) => WalkRepository(ref.watch(databaseProvider)),
);

final readingRepositoryProvider = Provider<ReadingRepository>(
  (ref) => ReadingRepository(ref.watch(databaseProvider)),
);

/// All walk sessions, newest first.
final walkSessionsProvider = StreamProvider<List<db.WalkSession>>(
  (ref) => ref.watch(walkRepositoryProvider).watchSessions(),
);
