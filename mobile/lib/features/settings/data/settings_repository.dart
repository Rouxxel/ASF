import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const int bytesPerMb = 1024 * 1024;
const int bytesPerGb = 1024 * bytesPerMb;

/// Selectable storage thresholds, in bytes.
const List<int> storageThresholdOptions = [
  500 * bytesPerMb,
  1 * bytesPerGb,
  2 * bytesPerGb,
  5 * bytesPerGb,
];

/// Default storage threshold (1 GB).
const int defaultStorageThresholdBytes = bytesPerGb;

/// Persists user settings in `shared_preferences`.
class SettingsRepository {
  const SettingsRepository();

  static const String storageThresholdKey = 'storage_threshold_bytes';

  Future<int> loadStorageThresholdBytes() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(storageThresholdKey) ?? defaultStorageThresholdBytes;
  }

  Future<void> saveStorageThresholdBytes(int bytes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(storageThresholdKey, bytes);
  }
}

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => const SettingsRepository(),
);

/// The user's storage threshold in bytes. Falls back to the 1 GB default if
/// preferences cannot be read.
class StorageThresholdNotifier extends AsyncNotifier<int> {
  @override
  Future<int> build() async {
    try {
      return await ref
          .read(settingsRepositoryProvider)
          .loadStorageThresholdBytes();
    } catch (_) {
      return defaultStorageThresholdBytes;
    }
  }

  Future<void> setThreshold(int bytes) async {
    state = AsyncData(bytes);
    await ref.read(settingsRepositoryProvider).saveStorageThresholdBytes(bytes);
  }
}

final storageThresholdBytesProvider =
    AsyncNotifierProvider<StorageThresholdNotifier, int>(
      StorageThresholdNotifier.new,
    );
