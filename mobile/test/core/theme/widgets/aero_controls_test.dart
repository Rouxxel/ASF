import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/tokens.dart';
import 'package:mobile/core/theme/widgets/aero_capacity_bar.dart';
import 'package:mobile/core/theme/widgets/aero_slider.dart';
import 'package:mobile/core/theme/widgets/aero_toggle.dart';

Widget _host(Widget child, {double width = 320, double textScale = 1.0}) {
  return MaterialApp(
    theme: asfTheme(),
    home: MediaQuery(
      data: MediaQueryData(
        size: Size(width, 640),
        textScaler: TextScaler.linear(textScale),
      ),
      child: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: Padding(padding: const EdgeInsets.all(16), child: child),
          ),
        ),
      ),
    ),
  );
}

/// Hosts a stateful [AeroSlider] that records every reported value.
class _SliderHarness extends StatefulWidget {
  const _SliderHarness({
    required this.values,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.initial = 0.5,
  });

  final List<double> values;
  final double min;
  final double max;
  final int? divisions;
  final double initial;

  @override
  State<_SliderHarness> createState() => _SliderHarnessState();
}

class _SliderHarnessState extends State<_SliderHarness> {
  late double _value = widget.initial;

  @override
  Widget build(BuildContext context) => AeroSlider(
    value: _value,
    min: widget.min,
    max: widget.max,
    divisions: widget.divisions,
    label: _value.toStringAsFixed(1),
    onChanged: (v) {
      widget.values.add(v);
      setState(() => _value = v);
    },
  );
}

void main() {
  group('AeroSlider', () {
    testWidgets('drag reports values within min and max', (tester) async {
      final values = <double>[];
      await tester.pumpWidget(
        _host(_SliderHarness(values: values, min: 30, max: 90, initial: 60)),
      );
      final slider = find.byType(AeroSlider);
      await tester.drag(slider, const Offset(-1000, 0));
      await tester.pump();
      await tester.drag(slider, const Offset(1000, 0));
      await tester.pump();

      expect(values, isNotEmpty);
      expect(values.every((v) => v >= 30 && v <= 90), isTrue);
      expect(values, contains(30));
      expect(values.last, 90);
    });

    testWidgets('divisions snap reported values to steps', (tester) async {
      final values = <double>[];
      await tester.pumpWidget(
        _host(
          _SliderHarness(
            values: values,
            min: -10,
            max: 10,
            divisions: 40,
            initial: 0,
          ),
        ),
      );
      await tester.drag(find.byType(AeroSlider), const Offset(37, 0));
      await tester.pump();
      await tester.drag(find.byType(AeroSlider), const Offset(-61, 0));
      await tester.pump();

      expect(values, isNotEmpty);
      for (final v in values) {
        expect(v, inInclusiveRange(-10, 10));
        // 0.5 steps.
        expect((v * 2) - (v * 2).roundToDouble(), closeTo(0, 1e-9));
      }
    });

    testWidgets('tap position maps to the value', (tester) async {
      final values = <double>[];
      await tester.pumpWidget(
        _host(_SliderHarness(values: values, divisions: 4, initial: 0)),
      );
      final rect = tester.getRect(find.byType(AeroSlider));
      await tester.tapAt(Offset(rect.right - 2, rect.center.dy));
      await tester.pump();
      expect(values.last, 1);
    });

    testWidgets('is inert when onChanged is null', (tester) async {
      await tester.pumpWidget(
        _host(const AeroSlider(value: 0.3, onChanged: null)),
      );
      await tester.drag(find.byType(AeroSlider), const Offset(200, 0));
      await tester.pump();
      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.onChanged, isNull);
      expect(slider.value, 0.3);
    });

    testWidgets('clamps an out-of-range value and forwards Slider props', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          AeroSlider(
            value: 150,
            min: 30,
            max: 90,
            divisions: 12,
            label: '90 dB',
            onChanged: (_) {},
          ),
        ),
      );
      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.value, 90);
      expect(slider.min, 30);
      expect(slider.max, 90);
      expect(slider.divisions, 12);
      expect(slider.label, '90 dB');
      expect(tester.takeException(), isNull);
    });
  });

  group('AeroToggle', () {
    testWidgets('reports changes on tap', (tester) async {
      final changes = <bool>[];
      var value = false;
      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (context, setState) => AeroToggle(
              value: value,
              label: 'Cafes',
              icon: Icons.local_cafe,
              onChanged: (v) {
                changes.add(v);
                setState(() => value = v);
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('Cafes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cafes'));
      await tester.pumpAndSettle();
      expect(changes, [true, false]);
    });

    testWidgets('renders off as recessed chrome and on as crimson gel', (
      tester,
    ) async {
      BoxDecoration decorationOf() {
        final container = tester.widget<AnimatedContainer>(
          find.descendant(
            of: find.byType(AeroToggle),
            matching: find.byType(AnimatedContainer),
          ),
        );
        return container.decoration! as BoxDecoration;
      }

      await tester.pumpWidget(
        _host(AeroToggle(value: false, label: 'Quiet', onChanged: (_) {})),
      );
      final off = decorationOf();
      expect(off.gradient, AsfGradients.recessedChrome);
      expect(off.boxShadow, isEmpty);
      expect(
        tester.getSemantics(find.byType(AeroToggle)),
        matchesSemantics(
          label: 'Quiet',
          isButton: true,
          hasToggledState: true,
          isToggled: false,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );

      await tester.pumpWidget(
        _host(AeroToggle(value: true, label: 'Quiet', onChanged: (_) {})),
      );
      await tester.pumpAndSettle();
      final on = decorationOf();
      expect(on.gradient!.colors.first, AsfColors.crimsonPulse);
      expect(on.boxShadow, isNotEmpty);
      expect(
        tester.getSemantics(find.byType(AeroToggle)),
        matchesSemantics(
          label: 'Quiet',
          isButton: true,
          hasToggledState: true,
          isToggled: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
    });

    testWidgets('is inert when onChanged is null', (tester) async {
      await tester.pumpWidget(
        _host(const AeroToggle(value: true, label: 'Off', onChanged: null)),
      );
      await tester.tap(find.text('Off'));
      await tester.pump();
      expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    });

    testWidgets('long label stays on one line at 320 dp and 1.3x text', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final label in [
                'Storage',
                'Settings',
                'A very long category label that cannot fit',
              ])
                AeroToggle(
                  value: label == 'Settings',
                  label: label,
                  icon: Icons.tune,
                  onChanged: (_) {},
                ),
            ],
          ),
          textScale: 1.3,
        ),
      );
      expect(tester.takeException(), isNull);
      for (final text in tester.widgetList<Text>(
        find.descendant(
          of: find.byType(AeroToggle),
          matching: find.byType(Text),
        ),
      )) {
        expect(text.maxLines, 1);
        expect(text.softWrap, isFalse);
      }
    });
  });

  group('AeroCapacityBar', () {
    double fillWidth(WidgetTester tester) =>
        tester.getSize(find.byKey(AeroCapacityBar.fillKey)).width;

    double trackWidth(WidgetTester tester) =>
        tester.getSize(find.byType(AeroCapacityBar)).width -
        2 * AeroCapacityBar.bezel;

    testWidgets('fill width follows the value', (tester) async {
      await tester.pumpWidget(_host(const AeroCapacityBar(value: 0.25)));
      expect(fillWidth(tester), closeTo(trackWidth(tester) * 0.25, 0.01));
    });

    testWidgets('clamps values to 0..1', (tester) async {
      const over = AeroCapacityBar(value: 1.7);
      const under = AeroCapacityBar(value: -0.4);
      const nan = AeroCapacityBar(value: double.nan);
      expect(over.clampedValue, 1);
      expect(under.clampedValue, 0);
      expect(nan.clampedValue, 0);

      await tester.pumpWidget(_host(over));
      expect(fillWidth(tester), closeTo(trackWidth(tester), 0.01));
      await tester.pumpWidget(_host(under));
      expect(fillWidth(tester), 0);
      await tester.pumpWidget(_host(nan));
      expect(fillWidth(tester), 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows a warning glow only above the threshold', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const AeroCapacityBar(value: 0.5)));
      expect(find.byKey(AeroCapacityBar.warningGlowKey), findsNothing);

      await tester.pumpWidget(_host(const AeroCapacityBar(value: 0.9)));
      expect(find.byKey(AeroCapacityBar.warningGlowKey), findsNothing);

      await tester.pumpWidget(_host(const AeroCapacityBar(value: 0.95)));
      expect(find.byKey(AeroCapacityBar.warningGlowKey), findsOneWidget);
      final glow = tester.widget<DecoratedBox>(
        find.byKey(AeroCapacityBar.warningGlowKey),
      );
      expect(
        (glow.decoration as BoxDecoration).boxShadow,
        AsfShadows.glowAccent,
      );

      await tester.pumpWidget(
        _host(const AeroCapacityBar(value: 0.6, warningThreshold: 0.5)),
      );
      expect(find.byKey(AeroCapacityBar.warningGlowKey), findsOneWidget);
    });

    testWidgets('exposes the percentage to semantics', (tester) async {
      await tester.pumpWidget(
        _host(const AeroCapacityBar(value: 0.42, semanticsLabel: 'Storage')),
      );
      expect(find.bySemanticsLabel('Storage'), findsOneWidget);
      expect(tester.getSemantics(find.byType(AeroCapacityBar)).value, '42%');
    });
  });

  testWidgets('controls fit at 640x320 with 1.3x text scale', (tester) async {
    tester.view.physicalSize = const Size(640, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: asfTheme(),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(640, 320),
            textScaler: TextScaler.linear(1.3),
          ),
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  AeroSlider(value: 70, min: 30, max: 90, onChanged: (_) {}),
                  AeroToggle(value: true, label: 'Settings', onChanged: (_) {}),
                  const SizedBox(height: 8),
                  const AeroCapacityBar(value: 0.95),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
