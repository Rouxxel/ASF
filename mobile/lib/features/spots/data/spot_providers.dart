import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/database_provider.dart';
import '../../../core/services/app_paths.dart';
import '../domain/spot.dart';
import 'spot_repository.dart';

final spotRepositoryProvider = FutureProvider<SpotRepository>((ref) async {
  final paths = await ref.watch(appPathsProvider.future);
  return SpotRepository(ref.watch(databaseProvider), paths);
});

/// All saved spots, newest first.
final spotsProvider = StreamProvider<List<Spot>>((ref) async* {
  final repo = await ref.watch(spotRepositoryProvider.future);
  yield* repo.watchAll();
});

/// A single spot by id, or null if it does not exist.
final spotByIdProvider = FutureProvider.family<Spot?, int>((ref, id) async {
  final repo = await ref.watch(spotRepositoryProvider.future);
  return repo.getById(id);
});
