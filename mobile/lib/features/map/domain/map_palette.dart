import 'dart:ui' show Color;

import 'package:flutter/foundation.dart' show immutable, listEquals;

import 'db_color_scale.dart';

/// One color per [DbBand] for the Map Radar heatmap blobs and reading dots.
///
/// Slots are named after the bands, quiet to loud: [green] (< 45 dB),
/// [yellow] (45 to 65), [orange] (65 to 80) and [red] (80+). The band
/// thresholds come from [DbColorScale] and do not change with the palette.
@immutable
class MapPalette {
  const MapPalette({
    required this.green,
    required this.yellow,
    required this.orange,
    required this.red,
  });

  /// Builds a palette from four colors in band order (quiet to loud).
  factory MapPalette.fromColors(List<Color> colors) {
    if (colors.length != DbBand.values.length) {
      throw ArgumentError.value(colors, 'colors', 'needs exactly 4 colors');
    }
    return MapPalette(
      green: colors[0],
      yellow: colors[1],
      orange: colors[2],
      red: colors[3],
    );
  }

  /// Parses four ARGB ints in band order. Returns null unless [argb] holds
  /// exactly four values in the 32-bit range.
  static MapPalette? fromArgb(List<int> argb) {
    if (argb.length != DbBand.values.length) return null;
    if (argb.any((v) => v < 0 || v > 0xFFFFFFFF)) return null;
    return MapPalette.fromColors([for (final v in argb) Color(v)]);
  }

  /// The current [DbColorScale] colors.
  static const MapPalette standard = MapPalette(
    green: DbBandColors.green,
    yellow: DbBandColors.yellow,
    orange: DbBandColors.orange,
    red: DbBandColors.red,
  );

  /// Viridis-like ramp, readable with common color vision deficiencies.
  static const MapPalette colorblindSafe = MapPalette(
    green: Color(0xFF3B528B), // dark blue
    yellow: Color(0xFF21918C), // teal
    orange: Color(0xFF5EC962), // green
    red: Color(0xFFFDE725), // yellow
  );

  /// Cold to hot, like a thermal camera.
  static const MapPalette thermal = MapPalette(
    green: Color(0xFF2B6CFF), // blue
    yellow: Color(0xFF00E5FF), // cyan
    orange: Color(0xFFFFE14D), // yellow
    red: Color(0xFFFF2A1F), // red
  );

  /// Four emerald shades, dim to bright.
  static const MapPalette monoEmerald = MapPalette(
    green: Color(0xFF0A5C35),
    yellow: Color(0xFF00A050),
    orange: Color(0xFF00F078),
    red: Color(0xFFB4FFD6),
  );

  /// Four crimson shades, dim to bright.
  static const MapPalette monoCrimson = MapPalette(
    green: Color(0xFF5C0A14),
    yellow: Color(0xFF9E1022),
    orange: Color(0xFFFF1E38),
    red: Color(0xFFFF9AA6),
  );

  final Color green;
  final Color yellow;
  final Color orange;
  final Color red;

  /// The four colors in band order (quiet to loud).
  List<Color> get colors => [green, yellow, orange, red];

  /// The four colors as ARGB ints in band order, for persistence.
  List<int> toArgb() => [for (final c in colors) c.toARGB32()];

  /// Color of [band].
  Color colorForBand(DbBand band) => switch (band) {
    DbBand.green => green,
    DbBand.yellow => yellow,
    DbBand.orange => orange,
    DbBand.red => red,
  };

  /// Color of the band [db] falls in ([DbColorScale.bandFor]).
  Color colorFor(double db) => colorForBand(DbColorScale.bandFor(db));

  /// Copy with [band] set to [color].
  MapPalette withBand(DbBand band, Color color) => MapPalette(
    green: band == DbBand.green ? color : green,
    yellow: band == DbBand.yellow ? color : yellow,
    orange: band == DbBand.orange ? color : orange,
    red: band == DbBand.red ? color : red,
  );

  @override
  bool operator ==(Object other) =>
      other is MapPalette && listEquals(other.toArgb(), toArgb());

  @override
  int get hashCode => Object.hashAll(toArgb());

  @override
  String toString() =>
      'MapPalette(${[for (final v in toArgb()) '0x${v.toRadixString(16)}'].join(', ')})';
}

/// Selectable map palettes. [custom] uses the user's four colors.
enum MapPalettePreset {
  standard('default', 'Default', MapPalette.standard),
  colorblindSafe(
    'colorblind_safe',
    'Colorblind safe',
    MapPalette.colorblindSafe,
  ),
  thermal('thermal', 'Thermal', MapPalette.thermal),
  monoEmerald('mono_emerald', 'Mono emerald', MapPalette.monoEmerald),
  monoCrimson('mono_crimson', 'Mono crimson', MapPalette.monoCrimson),
  custom('custom', 'Custom', null);

  const MapPalettePreset(this.id, this.label, this.palette);

  /// Stable id stored in preferences.
  final String id;

  /// Display name.
  final String label;

  /// Fixed colors of this preset; null for [custom].
  final MapPalette? palette;

  /// Preset with [id], or null if unknown.
  static MapPalettePreset? fromId(String? id) {
    for (final p in values) {
      if (p.id == id) return p;
    }
    return null;
  }
}

/// The stored palette choice: the selected [preset] and the user's [custom]
/// colors (kept while another preset is selected).
@immutable
class MapPaletteSettings {
  const MapPaletteSettings({
    this.preset = MapPalettePreset.standard,
    this.custom = MapPalette.standard,
  });

  final MapPalettePreset preset;

  /// Colors used when [preset] is [MapPalettePreset.custom]. Defaults to the
  /// [MapPalette.standard] colors.
  final MapPalette custom;

  /// The active palette.
  MapPalette get palette => preset.palette ?? custom;

  MapPaletteSettings copyWith({MapPalettePreset? preset, MapPalette? custom}) =>
      MapPaletteSettings(
        preset: preset ?? this.preset,
        custom: custom ?? this.custom,
      );

  @override
  bool operator ==(Object other) =>
      other is MapPaletteSettings &&
      other.preset == preset &&
      other.custom == custom;

  @override
  int get hashCode => Object.hash(preset, custom);

  @override
  String toString() => 'MapPaletteSettings(${preset.id}, custom: $custom)';
}

/// Default palette settings: the Default preset with default custom colors.
const MapPaletteSettings defaultMapPaletteSettings = MapPaletteSettings();
