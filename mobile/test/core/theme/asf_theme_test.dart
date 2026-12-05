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
