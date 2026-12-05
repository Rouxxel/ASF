import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/tokens.dart';
import 'package:mobile/core/theme/widgets/gel_button.dart';
import 'package:mobile/core/theme/widgets/glass_panel.dart';
import 'package:mobile/core/theme/widgets/led_readout.dart';

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('GlassPanel shows its child', (tester) async {
    await tester.pumpWidget(_host(const GlassPanel(child: Text('inside'))));
    expect(find.text('inside'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  testWidgets('GelButton shows child and invokes onPressed on tap', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _host(GelButton(onPressed: () => taps++, child: const Text('Go'))),
    );
    expect(find.text('Go'), findsOneWidget);
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets('GelButton is inert when onPressed is null', (tester) async {
    await tester.pumpWidget(
      _host(const GelButton(onPressed: null, child: Text('Off'))),
    );
    await tester.tap(find.text('Off'));
    await tester.pumpAndSettle();
    expect(find.text('Off'), findsOneWidget);
    final scale = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
    expect(scale.scale, 1);
  });

  testWidgets('GelButton compresses to the press scale while held', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(GelButton(onPressed: () {}, child: const Text('Go'))),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Go')),
    );
    await tester.pump();
    expect(
      tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
      AsfDurations.pressScale,
    );
    await gesture.up();
    await tester.pump();
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
  });

  testWidgets('GelButton with pulse animates and disposes cleanly', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(GelButton(onPressed: () {}, pulse: true, child: const Text('P'))),
    );
    await tester.pump(AsfDurations.pulse);
    expect(find.text('P'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('LedReadout shows value and label', (tester) async {
    await tester.pumpWidget(
      _host(const LedReadout(value: '62.5', label: 'dB')),
    );
    expect(find.text('62.5'), findsOneWidget);
    expect(find.text('dB'), findsOneWidget);
  });

  test('theme widgets do not import features/', () {
    final dir = Directory('lib/core/theme/widgets');
    final files = dir.listSync().whereType<File>().where(
      (f) => f.path.endsWith('.dart'),
    );
    expect(files, isNotEmpty);
    for (final f in files) {
      expect(f.readAsStringSync(), isNot(contains('features/')));
    }
  });
}
