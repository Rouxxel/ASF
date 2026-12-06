import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/tokens.dart';

double _channel(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color c) =>
    0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b);

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

int _hex(Color c) => c.toARGB32();

void main() {
  test('palette matches the design spec', () {
    expect(_hex(AsfColors.main), 0xFF070709);
    expect(_hex(AsfColors.secondary), 0xFF5C0A14);
    expect(_hex(AsfColors.accent), 0xFFFF1E38);
    expect(_hex(AsfColors.extra), 0xFF00F078);
    expect(_hex(AsfColors.chrome), 0xFF1A1D24);
    expect(_hex(AsfColors.silver), 0xFF9BA1AE);
    expect(_hex(AsfColors.text), 0xFFF2F4F7);
  });

  test('AESTHETIC.md section 2 tokens have the spec hex values', () {
    // Core palette.
    expect(_hex(AsfColors.obsidianVoid), 0xFF070709);
    expect(_hex(AsfColors.bloodLacquer), 0xFF5C0A14);
    expect(_hex(AsfColors.crimsonPulse), 0xFFFF1E38);
    expect(_hex(AsfColors.phosphorEmerald), 0xFF00F078);
    // Extended tokens.
    expect(_hex(AsfColors.amberPeak), 0xFFFFB800);
    expect(_hex(AsfColors.chromeLight), 0xFF3A3F4B);
    expect(_hex(AsfColors.chromeMid), 0xFF2B303A);
    expect(_hex(AsfColors.chromeDark), 0xFF14161B);
    expect(_hex(AsfColors.smokedChrome), 0xFF1A1D24);
    expect(_hex(AsfColors.textPrimary), 0xFFF2F4F7);
    expect(_hex(AsfColors.textMuted), 0xFF9BA1AE);
    expect(_hex(AsfColors.specularWhite), 0xFFFFFFFF);
  });

  test('section 3 materials use the spec values', () {
    expect(_hex(AsfColors.specularRim), 0x38FFFFFF); // 0.22
    expect(_hex(AsfColors.crimsonRim), 0x2EFF1E38); // 0.18
    expect(_hex(AsfColors.innerHighlight), 0x40FFFFFF); // 0.25
    expect(_hex(AsfColors.glossTop), 0x6BFFFFFF); // 0.42
    expect(_hex(AsfColors.glossBottom), 0x0AFFFFFF); // 0.04
    expect(_hex(AsfColors.crimsonHairline), 0x59FF1E38); // 0.35
    expect(_hex(AsfColors.sheen), 0x59FFFFFF); // 0.35
    expect(AsfGradients.gelGloss.stops, [0.0, 0.48, 0.49]);
    expect(AsfGradients.liquidChrome.colors, [
      AsfColors.chromeLight,
      AsfColors.chromeDark,
      AsfColors.chromeMid,
    ]);
    expect(AsfGradients.capacity.colors.first, AsfColors.phosphorEmerald);
    expect(AsfGradients.capacity.colors.last, AsfColors.crimsonPulse);
    expect(_hex(AsfShadows.gelBloom.single.color), 0x73FF1E38); // 0.45
    expect(AsfShadows.gelBloom.single.blurRadius, 16);
    expect(_hex(AsfShadows.gelInnerGlowColor), 0xA6FF1E38); // 0.65
    expect(AsfShadows.vfdGlow(AsfColors.amberPeak), hasLength(2));
    expect(AsfDurations.hardwarePressScale, 0.95);
    expect(AsfDurations.orbFade, const Duration(milliseconds: 180));
    expect(AsfDurations.backgroundBreathScale, 1.05);
  });

  test('existing token names keep their values', () {
    expect(_hex(AsfColors.white), 0xFFFFFFFF);
    expect(_hex(AsfColors.black), 0xFF000000);
    expect(_hex(AsfColors.glassBorderTop), 0x3DFFFFFF);
    expect(_hex(AsfColors.glassBorderBottom), 0x38FF1E38);
    expect(AsfGradients.gloss.stops, [0.0, 0.48, 0.49]);
    expect(AsfDurations.pressScale, 0.97);
    expect(AsfDurations.pulse, const Duration(milliseconds: 2500));
    expect(AsfGlass.blurSigma, 18);
  });

  test('component defaults follow the Aero style', () {
    final theme = asfTheme();
    expect(theme.dialogTheme.backgroundColor, AsfColors.glassSurface);
    expect(theme.snackBarTheme.backgroundColor, AsfColors.glassSurface);
    expect(theme.snackBarTheme.behavior, SnackBarBehavior.floating);
    expect(theme.snackBarTheme.actionTextColor, AsfColors.crimsonPulse);
    expect(theme.bottomSheetTheme.modalBackgroundColor, AsfColors.glassSurface);
    expect(theme.bottomSheetTheme.modalBarrierColor, AsfColors.scrim);
    expect(theme.sliderTheme.activeTrackColor, AsfColors.crimsonPulse);
    expect(theme.sliderTheme.inactiveTrackColor, AsfColors.chromeDark);
    expect(theme.chipTheme.selectedColor, AsfColors.crimsonPulse);
    expect(theme.chipTheme.backgroundColor, AsfColors.chromeDark);
    expect(theme.progressIndicatorTheme.color, AsfColors.crimsonPulse);
    expect(theme.progressIndicatorTheme.linearTrackColor, AsfColors.chromeDark);
    const on = {WidgetState.selected};
    const off = <WidgetState>{};
    expect(theme.switchTheme.trackColor?.resolve(on), AsfColors.crimsonPulse);
    expect(theme.switchTheme.trackColor?.resolve(off), AsfColors.chromeDark);
    expect(theme.switchTheme.thumbColor?.resolve(on), AsfColors.textPrimary);
  });

  testWidgets('themed Material components render without errors', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: asfTheme(),
        home: Scaffold(
          body: Column(
            children: [
              Switch(value: true, onChanged: (_) {}),
              Slider(value: 0.5, onChanged: (_) {}),
              const Chip(label: Text('Chip')),
              const LinearProgressIndicator(value: 0.4),
            ],
          ),
        ),
      ),
    );
    final context = tester.element(find.byType(Column));
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => const Text('Sheet'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sheet'), findsOneWidget);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Snack')));
    await tester.pumpAndSettle();
    expect(find.text('Snack'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('primary text has at least 7:1 contrast on main and secondary', () {
    expect(
      _contrast(AsfColors.text, AsfColors.main),
      greaterThanOrEqualTo(7.0),
    );
    expect(
      _contrast(AsfColors.text, AsfColors.secondary),
      greaterThanOrEqualTo(7.0),
    );
  });

  test('asfTheme is a dark Material 3 theme with bundled fonts', () {
    final theme = asfTheme();
    expect(theme.useMaterial3, isTrue);
    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, AsfColors.main);
    expect(theme.colorScheme.primary, AsfColors.accent);
    expect(theme.textTheme.bodyMedium?.fontFamily, 'Inter');
    expect(theme.textTheme.labelSmall?.fontFamily, 'JetBrainsMono');
  });

  test('font files and license texts are bundled', () {
    for (final f in [
      'Inter-Regular.ttf',
      'Inter-Medium.ttf',
      'Inter-SemiBold.ttf',
      'Inter-Bold.ttf',
      'JetBrainsMono-Regular.ttf',
      'JetBrainsMono-Medium.ttf',
      'JetBrainsMono-Bold.ttf',
      'OFL-Inter.txt',
      'OFL-JetBrainsMono.txt',
    ]) {
      expect(File('assets/fonts/$f').existsSync(), isTrue, reason: f);
    }
  });
}
