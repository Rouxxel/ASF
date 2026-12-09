import 'dart:ui' show Color;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../map/domain/db_color_scale.dart';
import '../../map/domain/map_palette.dart';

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
  static const String mapPalettePresetKey = 'map_palette_preset';

  /// Custom palette colors: four ARGB ints (as decimal strings), quiet to
  /// loud.
  static const String mapPaletteCustomKey = 'map_palette_custom';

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

  /// Loads the map palette choice. An unknown preset id falls back to
  /// Default; missing or malformed custom colors fall back to the Default
  /// colors (and a Custom selection without valid colors to Default).
  Future<MapPaletteSettings> loadMapPalette() async {
    final prefs = await SharedPreferences.getInstance();
    final preset =
        MapPalettePreset.fromId(_readString(prefs, mapPalettePresetKey)) ??
        defaultMapPaletteSettings.preset;
    final custom = _readCustomPalette(prefs);
    if (custom == null) {
      return MapPaletteSettings(
        preset: preset == MapPalettePreset.custom
            ? defaultMapPaletteSettings.preset
            : preset,
      );
    }
    return MapPaletteSettings(preset: preset, custom: custom);
  }

  Future<void> saveMapPalette(MapPaletteSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(mapPalettePresetKey, settings.preset.id);
    await prefs.setStringList(mapPaletteCustomKey, [
      for (final argb in settings.custom.toArgb()) '$argb',
    ]);
  }

  static String? _readString(SharedPreferences prefs, String key) {
    final value = prefs.get(key);
    return value is String ? value : null;
  }

  static MapPalette? _readCustomPalette(SharedPreferences prefs) {
    final value = prefs.get(mapPaletteCustomKey);
    if (value is! List) return null;
    final argb = <int>[];
    for (final item in value) {
      final parsed = item is String ? int.tryParse(item) : null;
      if (parsed == null) return null;
      argb.add(parsed);
    }
    return MapPalette.fromArgb(argb);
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

/// The map palette choice (preset plus custom colors). Falls back to
/// [defaultMapPaletteSettings] if preferences cannot be read.
class MapPaletteSettingsNotifier extends AsyncNotifier<MapPaletteSettings> {
  @override
  Future<MapPaletteSettings> build() async {
    try {
      return await ref.read(settingsRepositoryProvider).loadMapPalette();
    } catch (_) {
      return defaultMapPaletteSettings;
    }
  }

  /// Selects [preset]. The custom colors are kept.
  Future<void> setPreset(MapPalettePreset preset) async {
    await _save((await future).copyWith(preset: preset));
  }

  /// Sets the custom color of [band] and selects [MapPalettePreset.custom].
  Future<void> setCustomColor(DbBand band, Color color) async {
    final current = await future;
    await _save(
      current.copyWith(
        preset: MapPalettePreset.custom,
        custom: current.custom.withBand(band, color),
      ),
    );
  }

  /// Restores the Default preset and resets the custom colors to the
  /// Default colors.
  Future<void> resetToDefault() => _save(defaultMapPaletteSettings);

  Future<void> _save(MapPaletteSettings settings) async {
    state = AsyncData(settings);
    await ref.read(settingsRepositoryProvider).saveMapPalette(settings);
  }
}

final mapPaletteSettingsProvider =
    AsyncNotifierProvider<MapPaletteSettingsNotifier, MapPaletteSettings>(
      MapPaletteSettingsNotifier.new,
    );

/// The active map palette for the heatmap blobs and reading dots. Uses
/// [MapPalette.standard] until the stored choice has loaded.
final mapPaletteProvider = Provider<MapPalette>(
  (ref) =>
      ref.watch(mapPaletteSettingsProvider).value?.palette ??
      MapPalette.standard,
);
