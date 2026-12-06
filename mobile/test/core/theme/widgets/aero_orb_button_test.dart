import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/tokens.dart';
import 'package:mobile/core/theme/widgets/aero_orb_button.dart';

const _labels = {
  AeroOrbAction.filters: 'Filters',
  AeroOrbAction.walk: 'Walk',
  AeroOrbAction.pin: 'Pin',
  AeroOrbAction.scan: 'Scan',
  AeroOrbAction.storage: 'Storage',
  AeroOrbAction.settings: 'Settings',
};

Widget _host(Widget child, {double textScale = 1}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
    child: Scaffold(body: Center(child: child)),
  ),
);

List<AeroOrbButton> _allOrbs({
  void Function(AeroOrbAction)? onPressed,
  AeroOrbAction? active,
}) => [
  for (final action in AeroOrbAction.values)
    AeroOrbButton(
      action: action,
      label: _labels[action]!,
      active: action == active,
      onPressed: onPressed == null ? null : () => onPressed(action),
    ),
];

double _onOpacity(WidgetTester tester, [Finder? within]) {
  final finder = find.byKey(const ValueKey('aero-orb-on'));
  return tester
      .widget<AnimatedOpacity>(
        within == null ? finder : find.descendant(of: within, matching: finder),
      )
      .opacity;
}

String _assetOf(WidgetTester tester, Finder image) =>
    (tester.widget<Image>(image).image as AssetImage).assetName;

Future<void> _setSurface(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  test('every action maps to its bundled orb images', () {
    expect(AeroOrbAction.values.map((a) => a.name), [
      'filters',
      'walk',
      'pin',
      'scan',
      'storage',
      'settings',
    ]);
    expect(AeroOrbAction.walk.offAsset, 'assets/images/orb_off_walk.png');
    expect(AeroOrbAction.walk.onAsset, 'assets/images/orb_on_walk.png');
  });

  testWidgets('tapping an orb calls onPressed', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      _host(
        AeroOrbButton(
          action: AeroOrbAction.walk,
          label: 'Walk',
          onPressed: () => taps++,
        ),
      ),
    );
    await tester.tap(find.byType(AeroOrbButton));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(find.text('Walk'), findsOneWidget);
    expect(
      tester.getSize(find.byType(AeroOrbButton)),
      const Size.square(AeroOrbButton.defaultSize),
    );
  });

  testWidgets('null onPressed is inert: no press scale, no lit state', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(const AeroOrbButton(action: AeroOrbAction.pin, label: 'Pin')),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(AeroOrbButton)),
    );
    await tester.pump();
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    expect(_onOpacity(tester), 0);
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('pressing scales to 0.95 and lights the orb until release', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        AeroOrbButton(
          action: AeroOrbAction.scan,
          label: 'Scan',
          onPressed: () {},
        ),
      ),
    );
    expect(_onOpacity(tester), 0);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(AeroOrbButton)),
    );
    await tester.pump();
    expect(
      tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
      AsfDurations.hardwarePressScale,
    );
    expect(_onOpacity(tester), 1);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    expect(_onOpacity(tester), 0);
  });

  testWidgets('active orb shows the on image, inactive the off image', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AeroOrbButton(
              key: const ValueKey('active'),
              action: AeroOrbAction.storage,
              label: 'Storage',
              active: true,
              onPressed: () {},
            ),
            AeroOrbButton(
              key: const ValueKey('idle'),
              action: AeroOrbAction.storage,
              label: 'Storage',
              onPressed: () {},
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final active = find.byKey(const ValueKey('active'));
    final idle = find.byKey(const ValueKey('idle'));
    expect(_onOpacity(tester, active), 1);
    expect(_onOpacity(tester, idle), 0);

    final onImage = find.descendant(
      of: find.descendant(
        of: active,
        matching: find.byKey(const ValueKey('aero-orb-on')),
      ),
      matching: find.byType(Image),
    );
    expect(_assetOf(tester, onImage), AeroOrbAction.storage.onAsset);
    final offImage = find.descendant(
      of: idle,
      matching: find.byKey(const ValueKey('aero-orb-off')),
    );
    expect(_assetOf(tester, offImage), AeroOrbAction.storage.offAsset);
  });

  testWidgets('orb exposes its label to semantics', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(
        AeroOrbButton(
          action: AeroOrbAction.settings,
          label: 'Settings',
          onPressed: () {},
        ),
      ),
    );
    expect(find.bySemanticsLabel('Settings'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('label is a single non-wrapping line that scales down', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const SizedBox.square(
          dimension: 40,
          child: AeroOrbButton(
            action: AeroOrbAction.settings,
            label: 'Settings',
          ),
        ),
        textScale: 1.3,
      ),
    );
    final text = tester.widget<Text>(find.text('Settings'));
    expect(text.maxLines, 1);
    expect(text.softWrap, false);
    expect(
      find.ancestor(
        of: find.text('Settings'),
        matching: find.byType(FittedBox),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'horizontal dock at 320 dp width and 1.3x text: equal orbs, no overflow',
    (tester) async {
      await _setSurface(tester, const Size(320, 640));
      final pressed = <AeroOrbAction>[];
      await tester.pumpWidget(
        _host(
          AeroOrbDock(
            children: _allOrbs(
              onPressed: pressed.add,
              active: AeroOrbAction.walk,
            ),
          ),
          textScale: 1.3,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final sizes = [
        for (final e in find.byType(AeroOrbButton).evaluate())
          tester.getSize(find.byWidget(e.widget)),
      ];
      expect(sizes, hasLength(6));
      for (final s in sizes) {
        expect(s, sizes.first);
        expect(s.width, s.height);
        expect(s.width, greaterThan(0));
      }
      final dock = tester.getRect(find.byType(AeroOrbDock));
      expect(dock.width, lessThanOrEqualTo(320));
      final first = tester.getRect(find.byType(AeroOrbButton).first);
      final last = tester.getRect(find.byType(AeroOrbButton).last);
      expect(first.top, last.top);
      expect(last.left, greaterThan(first.left));

      await tester.tap(find.byType(AeroOrbButton).at(4));
      await tester.pumpAndSettle();
      expect(pressed, [AeroOrbAction.storage]);
    },
  );

  testWidgets(
    'vertical rail at 640x320 and 1.3x text: equal orbs, no overflow',
    (tester) async {
      await _setSurface(tester, const Size(640, 320));
      await tester.pumpWidget(
        _host(
          AeroOrbDock(direction: Axis.vertical, children: _allOrbs()),
          textScale: 1.3,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final orbs = find.byType(AeroOrbButton);
      expect(orbs, findsNWidgets(6));
      final firstSize = tester.getSize(orbs.first);
      for (var i = 0; i < 6; i++) {
        expect(tester.getSize(orbs.at(i)), firstSize);
      }
      expect(firstSize.width, firstSize.height);
      final dock = tester.getRect(find.byType(AeroOrbDock));
      expect(dock.height, lessThanOrEqualTo(320));
      final first = tester.getRect(orbs.first);
      final last = tester.getRect(orbs.last);
      expect(first.left, last.left);
      expect(last.top, greaterThan(first.top));
    },
  );

  test('orb size shrinks to fit and is capped at maxOrbSize', () {
    expect(AeroOrbDock.orbSizeFor(count: 6, mainExtent: 2000), 72);
    expect(AeroOrbDock.orbSizeFor(count: 6, mainExtent: double.infinity), 72);
    final tight = AeroOrbDock.orbSizeFor(count: 6, mainExtent: 320);
    expect(tight, lessThan(72));
    expect(tight * 6, lessThan(320));
    expect(AeroOrbDock.orbSizeFor(count: 0, mainExtent: 320), 0);
  });
}
