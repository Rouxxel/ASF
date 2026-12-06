import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/tokens.dart';
import 'package:mobile/core/theme/widgets/aero_faceplate.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget plate) {
    return tester.pumpWidget(
      MaterialApp(
        theme: asfTheme(),
        home: Scaffold(body: Center(child: plate)),
      ),
    );
  }

  BoxDecoration shell(WidgetTester tester) {
    final box = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(AeroFaceplate),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    return box.decoration as BoxDecoration;
  }

  testWidgets('wraps its child in a liquid-chrome shell with depth', (
    tester,
  ) async {
    await pump(tester, const AeroFaceplate(child: Text('PANEL')));

    expect(find.text('PANEL'), findsOneWidget);
    final decoration = shell(tester);
    expect(decoration.gradient, AsfGradients.liquidChrome);
    expect(decoration.boxShadow, AsfShadows.depth);
    expect(
      decoration.borderRadius,
      const BorderRadius.all(Radius.circular(14)),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('applies the default 16 px padding and a custom one', (
    tester,
  ) async {
    await pump(
      tester,
      const AeroFaceplate(child: SizedBox(width: 100, height: 40)),
    );
    expect(tester.getSize(find.byType(AeroFaceplate)), const Size(132, 72));

    await pump(
      tester,
      const AeroFaceplate(
        padding: EdgeInsets.all(20),
        child: SizedBox(width: 100, height: 40),
      ),
    );
    expect(tester.getSize(find.byType(AeroFaceplate)), const Size(140, 80));
  });

  testWidgets('paints with and without screws, even when tiny', (tester) async {
    for (final screws in [true, false]) {
      await pump(
        tester,
        AeroFaceplate(
          screws: screws,
          child: const SizedBox(width: 200, height: 80),
        ),
      );
      expect(tester.takeException(), isNull);
    }
    await pump(
      tester,
      const AeroFaceplate(padding: EdgeInsets.zero, child: SizedBox.shrink()),
    );
    expect(tester.takeException(), isNull);
  });
}
