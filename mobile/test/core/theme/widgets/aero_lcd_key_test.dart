import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/tokens.dart';
import 'package:mobile/core/theme/widgets/aero_hardware_key.dart';
import 'package:mobile/core/theme/widgets/aero_lcd_display.dart';

Widget _host(Widget child, {double textScale = 1}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(
      size: const Size(320, 640),
      textScaler: TextScaler.linear(textScale),
    ),
    child: Scaffold(body: Center(child: child)),
  ),
);

TextStyle _style(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!;

Finder _led(String label) => find.descendant(
  of: find.widgetWithText(AeroHardwareKey, label),
  matching: find.byKey(const ValueKey('aeroHardwareKeyLed')),
);

BoxDecoration _ledDecoration(WidgetTester tester, String label) {
  final box = tester.widget<AnimatedContainer>(_led(label));
  return box.decoration! as BoxDecoration;
}

Widget _deck() {
  return Padding(
    padding: const EdgeInsets.all(8),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Row(
          children: [
            Expanded(
              child: AeroLcdDisplay(
                value: '102.5',
                label: 'LEQ',
                unit: 'dB',
                valueFontSize: 40,
                glowColor: AsfColors.crimsonPulse,
              ),
            ),
            SizedBox(width: 6),
            Expanded(
              child: AeroLcdDisplay(value: '00:12:31', label: 'TIME'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final (icon, label) in [
              (Icons.play_arrow, 'START'),
              (Icons.pause, 'RESUME'),
              (Icons.stop, 'STOP'),
            ]) ...[
              Expanded(
                child: SizedBox(
                  height: 56,
                  child: AeroHardwareKey(
                    icon: icon,
                    label: label,
                    active: label == 'START',
                    onPressed: () {},
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
          ],
        ),
      ],
    ),
  );
}

void main() {
  group('AeroLcdDisplay', () {
    testWidgets('shows value, label and unit in JetBrains Mono', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const AeroLcdDisplay(
            value: '62.4',
            label: 'LEQ',
            unit: 'dB',
            glowColor: AsfColors.amberPeak,
          ),
        ),
      );

      for (final text in ['62.4', 'LEQ', 'dB']) {
        expect(find.text(text), findsOneWidget);
        expect(_style(tester, text).fontFamily, asfMonoFamily);
      }
    });

    testWidgets('value glows in the given color', (tester) async {
      await tester.pumpWidget(
        _host(
          const AeroLcdDisplay(
            value: '7',
            unit: 'dB',
            glowColor: AsfColors.crimsonPulse,
          ),
        ),
      );

      final value = _style(tester, '7');
      expect(value.color, AsfColors.crimsonPulse);
      expect(value.shadows, AsfShadows.vfdGlow(AsfColors.crimsonPulse));
      expect(value.fontFeatures, contains(const FontFeature.tabularFigures()));
      expect(
        _style(tester, 'dB').shadows,
        AsfShadows.vfdGlow(AsfColors.crimsonPulse),
      );
    });

    testWidgets('defaults to phosphor emerald and omits empty parts', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const AeroLcdDisplay(value: '12')));

      expect(_style(tester, '12').color, AsfColors.phosphorEmerald);
      expect(find.byType(Text), findsOneWidget);
    });

    testWidgets('exposes one semantics label', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(const AeroLcdDisplay(value: '3', label: 'SAVED')),
      );
      expect(find.bySemanticsLabel('SAVED 3'), findsOneWidget);
      handle.dispose();
    });
  });

  group('AeroHardwareKey', () {
    testWidgets('calls onPressed on tap and compresses while held', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          AeroHardwareKey(
            icon: Icons.play_arrow,
            label: 'START',
            onPressed: () => taps++,
          ),
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(AeroHardwareKey)),
      );
      await tester.pump();
      expect(
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
        AsfDurations.hardwarePressScale,
      );
      await gesture.up();
      await tester.pump();
      expect(taps, 1);
      expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);

      await tester.tap(find.text('START'));
      await tester.pump();
      expect(taps, 2);
    });

    testWidgets('is inert when onPressed is null', (tester) async {
      await tester.pumpWidget(
        _host(
          const AeroHardwareKey(
            icon: Icons.stop,
            label: 'STOP',
            onPressed: null,
            active: true,
          ),
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(AeroHardwareKey)),
      );
      await tester.pump();
      expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
      await gesture.up();
      await tester.pump();

      // A disabled key never shows a lit LED, even when marked active.
      expect(_ledDecoration(tester, 'STOP').color, AsfColors.chromeDark);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.stop)).color,
        isNot(AsfColors.crimsonPulse),
      );
      expect(
        tester.getSemantics(find.byType(AeroHardwareKey)),
        isSemantics(isButton: true, isEnabled: false, label: 'STOP'),
      );
    });

    testWidgets('shows its active LED state', (tester) async {
      Widget key({required bool active}) => _host(
        AeroHardwareKey(
          icon: Icons.pause,
          label: 'PAUSE',
          active: active,
          ledColor: AsfColors.amberPeak,
          onPressed: () {},
        ),
      );

      await tester.pumpWidget(key(active: false));
      expect(_ledDecoration(tester, 'PAUSE').color, AsfColors.chromeDark);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.pause)).color,
        AsfColors.amberPeak.withValues(alpha: 0.45),
      );

      await tester.pumpWidget(key(active: true));
      await tester.pump(AsfDurations.press);
      expect(_ledDecoration(tester, 'PAUSE').color, AsfColors.amberPeak);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.pause)).color,
        AsfColors.amberPeak,
      );
      expect(_style(tester, 'PAUSE').color, AsfColors.amberPeak);
      expect(
        tester.getSemantics(find.byType(AeroHardwareKey)),
        isSemantics(isButton: true, isEnabled: true, isSelected: true),
      );
    });

    testWidgets('caption is a single JetBrains Mono line', (tester) async {
      await tester.pumpWidget(
        _host(
          AeroHardwareKey(
            icon: Icons.play_arrow,
            label: 'START',
            onPressed: () {},
          ),
        ),
      );
      final text = tester.widget<Text>(find.text('START'));
      expect(text.maxLines, 1);
      expect(text.softWrap, isFalse);
      expect(text.style!.fontFamily, asfMonoFamily);
    });
  });

  group('layout', () {
    for (final size in const [Size(320, 640), Size(640, 320)]) {
      testWidgets('no overflow at ${size.width.toInt()}x${size.height.toInt()} '
          'with 1.3x text scale', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: const TextScaler.linear(1.3),
              ),
              child: Scaffold(body: Center(child: _deck())),
            ),
          ),
        );
        await tester.pump(AsfDurations.press);

        expect(tester.takeException(), isNull);
        expect(find.byType(AeroLcdDisplay), findsNWidgets(2));
        expect(find.byType(AeroHardwareKey), findsNWidgets(3));
        for (final label in ['START', 'RESUME', 'STOP']) {
          final key = tester.getRect(
            find.widgetWithText(AeroHardwareKey, label),
          );
          expect(key.right, lessThanOrEqualTo(size.width));
        }
      });
    }
  });
}
