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

/// Default microphone calibration offset, in dB.
const double defaultMicCalibrationOffsetDb = 0;

/// Lowest allowed microphone calibration offset, in dB.
const double minMicCalibrationOffsetDb = -10;

/// Highest allowed microphone calibration offset, in dB.
const double maxMicCalibrationOffsetDb = 10;

/// Step size of the microphone calibration offset, in dB.
const double micCalibrationOffsetStepDb = 0.5;

/// Clamps [offsetDb] to the allowed range and snaps it to the nearest
/// 0.5 dB step. Non-finite values fall back to the default.
double normalizeMicCalibrationOffset(double offsetDb) {
  if (!offsetDb.isFinite) return defaultMicCalibrationOffsetDb;
  final clamped = offsetDb.clamp(
    minMicCalibrationOffsetDb,
    maxMicCalibrationOffsetDb,
  );
  final snapped =
      (clamped / micCalibrationOffsetStepDb).round() *
      micCalibrationOffsetStepDb;
  // Avoid -0.0 so the value compares and displays as 0.
  return snapped == 0 ? 0 : snapped;
}

/// How the Walk screen visualizer draws the live audio.
enum VisualizerMode {
  /// Frequency band levels.
  spectrum,

  /// Recent overall dB levels over time.
  levelHistory,
}

/// Default visualizer mode.
const VisualizerMode defaultVisualizerMode = VisualizerMode.spectrum;

/// Which reading layers the Map screen draws. Spot markers and the location
/// marker are always shown.
enum MapLayerMode {
  /// Heatmap blobs with the reading dots on top.
  both,

  /// Heatmap blobs only.
  heatmap,

  /// Reading dots only.
  dots,

  /// Neither blobs nor dots.
  off,
}

/// Default map layer mode.
const MapLayerMode defaultMapLayerMode = MapLayerMode.both;

/// Persists user settings in `shared_preferences`.
class SettingsRepository {
  const SettingsRepository();

  static const String storageThresholdKey = 'storage_threshold_bytes';
  static const String micCalibrationOffsetKey = 'mic_calibration_offset_db';
  static const String visualizerModeKey = 'visualizer_mode';
  static const String mapLayerModeKey = 'map_layer_mode';

  Future<int> loadStorageThresholdBytes() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(storageThresholdKey) ?? defaultStorageThresholdBytes;
  }

  Future<void> saveStorageThresholdBytes(int bytes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(storageThresholdKey, bytes);
  }

  Future<double> loadMicCalibrationOffsetDb() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getDouble(micCalibrationOffsetKey);
    return stored == null
        ? defaultMicCalibrationOffsetDb
        : normalizeMicCalibrationOffset(stored);
  }

  Future<void> saveMicCalibrationOffsetDb(double offsetDb) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(
      micCalibrationOffsetKey,
      normalizeMicCalibrationOffset(offsetDb),
    );
  }

  Future<VisualizerMode> loadVisualizerMode() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(visualizerModeKey);
    for (final mode in VisualizerMode.values) {
      if (mode.name == stored) return mode;
    }
    return defaultVisualizerMode;
  }

  Future<void> saveVisualizerMode(VisualizerMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(visualizerModeKey, mode.name);
  }

  Future<MapLayerMode> loadMapLayerMode() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(mapLayerModeKey);
    for (final mode in MapLayerMode.values) {
      if (mode.name == stored) return mode;
    }
    return defaultMapLayerMode;
  }

  Future<void> saveMapLayerMode(MapLayerMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(mapLayerModeKey, mode.name);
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

/// The microphone calibration offset in dB, added to every measured level.
/// Falls back to 0 dB if preferences cannot be read.
class MicCalibrationOffsetNotifier extends AsyncNotifier<double> {
  @override
  Future<double> build() async {
    try {
      return await ref
          .read(settingsRepositoryProvider)
          .loadMicCalibrationOffsetDb();
    } catch (_) {
      return defaultMicCalibrationOffsetDb;
    }
  }

  /// Clamps and snaps [offsetDb] to 0.5 dB steps, then persists it.
  Future<void> setOffset(double offsetDb) async {
    final normalized = normalizeMicCalibrationOffset(offsetDb);
    state = AsyncData(normalized);
    await ref
        .read(settingsRepositoryProvider)
        .saveMicCalibrationOffsetDb(normalized);
  }
}

final micCalibrationOffsetProvider =
    AsyncNotifierProvider<MicCalibrationOffsetNotifier, double>(
      MicCalibrationOffsetNotifier.new,
    );

/// The Walk screen visualizer mode. Falls back to [VisualizerMode.spectrum]
/// if preferences cannot be read.
class VisualizerModeNotifier extends AsyncNotifier<VisualizerMode> {
  @override
  Future<VisualizerMode> build() async {
    try {
      return await ref.read(settingsRepositoryProvider).loadVisualizerMode();
    } catch (_) {
      return defaultVisualizerMode;
    }
  }

  Future<void> setMode(VisualizerMode mode) async {
    state = AsyncData(mode);
    await ref.read(settingsRepositoryProvider).saveVisualizerMode(mode);
  }
}

final visualizerModeProvider =
    AsyncNotifierProvider<VisualizerModeNotifier, VisualizerMode>(
      VisualizerModeNotifier.new,
    );

/// The Map screen layer mode. Falls back to [MapLayerMode.both] if
/// preferences cannot be read.
class MapLayerModeNotifier extends AsyncNotifier<MapLayerMode> {
  @override
  Future<MapLayerMode> build() async {
    try {
      return await ref.read(settingsRepositoryProvider).loadMapLayerMode();
    } catch (_) {
      return defaultMapLayerMode;
    }
  }

  Future<void> setMode(MapLayerMode mode) async {
    state = AsyncData(mode);
    await ref.read(settingsRepositoryProvider).saveMapLayerMode(mode);
  }
}

final mapLayerModeProvider =
    AsyncNotifierProvider<MapLayerModeNotifier, MapLayerMode>(
      MapLayerModeNotifier.new,
    );
