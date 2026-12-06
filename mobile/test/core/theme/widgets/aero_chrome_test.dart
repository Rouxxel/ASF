import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/motion.dart';
import 'package:mobile/core/theme/widgets/aero_background.dart';
import 'package:mobile/core/theme/widgets/aero_top_bar.dart';

const _portrait = Size(320, 640);
const _landscape = Size(640, 320);

void _setSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Widget _app(Widget home, {double textScale = 1, bool motion = false}) {
  return AeroMotion(
    enabled: motion,
    child: MaterialApp(
      theme: asfTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: home,
    ),
  );
}

Widget _screen({
  String title = 'Walk receiver',
  Widget? status,
  bool blurred = false,
  Widget? body,
}) {
  return Scaffold(
    appBar: AeroTopBar(title: title, status: status, blurred: blurred),
    body: AeroBackground(child: body),
  );
}

String _backgroundAsset(WidgetTester tester) {
  final image = tester.widget<Image>(
    find.descendant(
      of: find.byType(AeroBackground),
      matching: find.byType(Image),
    ),
  );
  return (image.image as AssetImage).assetName;
}

Transform _driftTransform(WidgetTester tester) => tester.widget<Transform>(
  find
      .ancestor(
        of: find.descendant(
          of: find.byType(AeroBackground),
          matching: find.byType(Image),
        ),
        matching: find.byType(Transform),
      )
      .first,
);

void main() {
  group('AeroBackground', () {
    testWidgets('uses the vertical image in portrait', (tester) async {
      _setSurface(tester, _portrait);
      await tester.pumpWidget(_app(_screen()));
      expect(_backgroundAsset(tester), AeroBackground.portraitAsset);
    });

    testWidgets('uses the horizontal image in landscape', (tester) async {
      _setSurface(tester, _landscape);
      await tester.pumpWidget(_app(_screen()));
      expect(_backgroundAsset(tester), AeroBackground.landscapeAsset);
    });

    testWidgets('switches image when the orientation changes', (tester) async {
      _setSurface(tester, _portrait);
      await tester.pumpWidget(_app(_screen()));
      expect(_backgroundAsset(tester), AeroBackground.portraitAsset);
      tester.view.physicalSize = _landscape;
      await tester.pump();
      expect(_backgroundAsset(tester), AeroBackground.landscapeAsset);
    });

    testWidgets('draws the vignette and the child on top', (tester) async {
      _setSurface(tester, _portrait);
      await tester.pumpWidget(_app(_screen(body: const Text('content'))));
      expect(find.text('content'), findsOneWidget);
      final vignette = find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).gradient is RadialGradient,
      );
      expect(
        find.descendant(of: find.byType(AeroBackground), matching: vignette),
        findsOneWidget,
      );
    });

    testWidgets('drifts and breathes while motion is enabled', (tester) async {
      _setSurface(tester, _portrait);
      await tester.pumpWidget(_app(_screen(), motion: true));
      final start = _driftTransform(tester).transform.clone();
      await tester.pump(const Duration(seconds: 6));
      final later = _driftTransform(tester).transform;
      expect(later, isNot(equals(start)));
      expect(later.getMaxScaleOnAxis(), greaterThan(1));
      expect(later.getMaxScaleOnAxis(), lessThanOrEqualTo(1.05 + 1e-9));
      // Remove the repeating animation before the test ends.
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('holds still with motion disabled', (tester) async {
      _setSurface(tester, _portrait);
      await tester.pumpWidget(_app(_screen()));
      await tester.pump(const Duration(seconds: 6));
      expect(_driftTransform(tester).transform, Matrix4.identity());
      await tester.pumpAndSettle();
    });
  });

  group('AeroTopBar', () {
    testWidgets('is a drop-in Scaffold.appBar with the bar height', (
      tester,
    ) async {
      _setSurface(tester, _portrait);
      await tester.pumpWidget(_app(_screen()));
      const bar = AeroTopBar(title: 'x');
      expect(bar, isA<PreferredSizeWidget>());
      expect(bar.preferredSize.height, AeroTopBar.height);
      expect(tester.getSize(find.byType(AeroTopBar)).height, AeroTopBar.height);
    });

    testWidgets('shows the title uppercase and the badge on a root route', (
      tester,
    ) async {
      _setSurface(tester, _portrait);
      await tester.pumpWidget(_app(_screen(title: 'Map radar')));
      expect(find.text('MAP RADAR'), findsOneWidget);
      expect(find.text('Map radar'), findsNothing);
      expect(find.byKey(AeroTopBar.badgeKey), findsOneWidget);
      expect(find.byKey(AeroTopBar.backKeyKey), findsNothing);
    });

    testWidgets('shows the back key on a pushed route and pops', (
      tester,
    ) async {
      _setSurface(tester, _portrait);
      await tester.pumpWidget(_app(_screen(title: 'Map radar')));
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => _screen(title: 'Settings')),
      );
      await tester.pumpAndSettle();

      expect(find.text('SETTINGS'), findsOneWidget);
      expect(find.byKey(AeroTopBar.backKeyKey), findsOneWidget);
      expect(find.byKey(AeroTopBar.badgeKey), findsNothing);
      final tooltip = tester.widget<Tooltip>(
        find.ancestor(
          of: find.byKey(AeroTopBar.backKeyKey),
          matching: find.byType(Tooltip),
        ),
      );
      expect(tooltip.message, 'Back');

      await tester.tap(find.byKey(AeroTopBar.backKeyKey));
      await tester.pumpAndSettle();
      expect(find.text('SETTINGS'), findsNothing);
      expect(find.text('MAP RADAR'), findsOneWidget);
      expect(find.byKey(AeroTopBar.badgeKey), findsOneWidget);
    });

    testWidgets('shows the status widget on the right', (tester) async {
      _setSurface(tester, _portrait);
      await tester.pumpWidget(
        _app(_screen(status: const AeroStatusLed(label: 'GPS LOCK'))),
      );
      final bar = tester.getRect(find.byType(AeroTopBar));
      final status = tester.getRect(find.byType(AeroStatusLed));
      expect(find.text('GPS LOCK'), findsOneWidget);
      expect(status.right, lessThanOrEqualTo(bar.right));
      expect(status.left, greaterThan(bar.center.dx));
    });

    testWidgets('blurs its backdrop only when blurred', (tester) async {
      _setSurface(tester, _portrait);
      await tester.pumpWidget(_app(_screen()));
      expect(
        find.descendant(
          of: find.byType(AeroTopBar),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
      await tester.pumpWidget(_app(_screen(blurred: true)));
      expect(
        find.descendant(
          of: find.byType(AeroTopBar),
          matching: find.byType(BackdropFilter),
        ),
        findsOneWidget,
      );
    });

    testWidgets('idle status LED renders without motion', (tester) async {
      _setSurface(tester, _portrait);
      await tester.pumpWidget(
        _app(
          _screen(status: const AeroStatusLed(label: 'NO GPS', active: false)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('NO GPS'), findsOneWidget);
    });
  });

  group('layout', () {
    for (final size in [_portrait, _landscape]) {
      testWidgets('no overflow at ${size.width.toInt()}x${size.height.toInt()} '
          'with 1.3x text', (tester) async {
        _setSurface(tester, size);
        await tester.pumpWidget(
          _app(
            _screen(
              title: 'Walk receiver extended title',
              status: const AeroStatusLed(label: 'MIC LIVE 72.4 dB'),
              body: const Center(child: Text('body')),
            ),
            textScale: 1.3,
          ),
        );
        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => _screen(
              title: 'Spot detail with a long name',
              status: const AeroStatusLed(label: 'PAUSED', active: false),
              blurred: true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(AeroTopBar.backKeyKey), findsOneWidget);
      });
    }
  });
}
