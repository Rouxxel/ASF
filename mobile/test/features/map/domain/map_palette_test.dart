import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/map/domain/db_color_scale.dart';
import 'package:mobile/features/map/domain/map_palette.dart';

void main() {
  group('MapPalettePreset', () {
    test('every fixed preset has four distinct colors', () {
      for (final preset in MapPalettePreset.values) {
        if (preset == MapPalettePreset.custom) {
          expect(preset.palette, isNull);
          continue;
        }
        final argb = preset.palette!.toArgb();
        expect(argb, hasLength(4), reason: preset.label);
        expect(argb.toSet(), hasLength(4), reason: preset.label);
      }
    });

    test('Default equals the DbColorScale colors', () {
      final palette = MapPalettePreset.standard.palette!;
      for (final band in DbBand.values) {
        expect(palette.colorForBand(band), DbColorScale.colorForBand(band));
      }
      for (final db in [0.0, 44.9, 45.0, 64.9, 65.0, 79.9, 80.0, 120.0]) {
        expect(palette.colorFor(db), DbColorScale.colorFor(db));
      }
    });

    test('ids and labels are unique and round-trip', () {
      expect(
        MapPalettePreset.values.map((p) => p.id).toSet(),
        hasLength(MapPalettePreset.values.length),
      );
      expect(MapPalettePreset.values.map((p) => p.label), [
        'Default',
        'Colorblind safe',
        'Thermal',
        'Mono emerald',
        'Mono crimson',
        'Custom',
      ]);
      for (final preset in MapPalettePreset.values) {
        expect(MapPalettePreset.fromId(preset.id), preset);
      }
      expect(MapPalettePreset.fromId('nope'), isNull);
      expect(MapPalettePreset.fromId(null), isNull);
    });
  });

  group('MapPalette', () {
    test('colorFor uses the unchanged dB band thresholds', () {
      const p = MapPalette.thermal;
      expect(p.colorFor(44.9), p.green);
      expect(p.colorFor(45), p.yellow);
      expect(p.colorFor(65), p.orange);
      expect(p.colorFor(80), p.red);
    });

    test('ARGB round trip and validation', () {
      const p = MapPalette.monoCrimson;
      expect(MapPalette.fromArgb(p.toArgb()), p);
      expect(MapPalette.fromArgb([1, 2, 3]), isNull);
      expect(MapPalette.fromArgb([1, 2, 3, -1]), isNull);
      expect(MapPalette.fromArgb([1, 2, 3, 0x100000000]), isNull);
      expect(
        () => MapPalette.fromColors(const [Color(0xFF000000)]),
        throwsArgumentError,
      );
    });

    test('withBand replaces one slot', () {
      const red = Color(0xFF123456);
      final p = MapPalette.standard.withBand(DbBand.red, red);
      expect(p.colors, [
        DbBandColors.green,
        DbBandColors.yellow,
        DbBandColors.orange,
        red,
      ]);
      expect(p == MapPalette.standard, isFalse);
      expect(
        MapPalette.fromColors(MapPalette.thermal.colors).hashCode,
        MapPalette.thermal.hashCode,
      );
    });
  });

  group('MapPaletteSettings', () {
    test('active palette is the preset or the custom colors', () {
      final custom = MapPalette.standard.withBand(
        DbBand.green,
        const Color(0xFF010203),
      );
      expect(defaultMapPaletteSettings.palette, MapPalette.standard);
      expect(
        MapPaletteSettings(
          preset: MapPalettePreset.thermal,
          custom: custom,
        ).palette,
        MapPalette.thermal,
      );
      expect(
        MapPaletteSettings(
          preset: MapPalettePreset.custom,
          custom: custom,
        ).palette,
        custom,
      );
    });
  });
}
