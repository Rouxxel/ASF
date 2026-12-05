import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/features/walk/presentation/status_banner.dart';
import 'package:mobile/features/walk/presentation/walk_controller.dart';

const _lowBattery = 'Paused: battery below 15%';
const _weakGps = 'Weak GPS signal';

class _TestController extends WalkController {
  @override
  WalkState build() => const WalkState(status: WalkStatus.running);

  void set(WalkState next) => state = next;
}

Widget _app(WalkState walk) => MaterialApp(
  theme: asfTheme(),
  home: Scaffold(body: StatusBanner(walk: walk)),
);

void main() {
  testWidgets('shows low battery banner when paused, hides when running', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const WalkState(status: WalkStatus.pausedLowBattery)),
    );
    expect(find.text(_lowBattery), findsOneWidget);

    await tester.pumpWidget(_app(const WalkState(status: WalkStatus.running)));
    expect(find.text(_lowBattery), findsNothing);
    expect(find.text(_weakGps), findsNothing);
  });

  testWidgets('weak GPS banner needs 3 consecutive rejections', (tester) async {
    await tester.pumpWidget(
      _app(const WalkState(status: WalkStatus.running, consecutiveRejected: 2)),
    );
    expect(find.text(_weakGps), findsNothing);

    await tester.pumpWidget(
      _app(const WalkState(status: WalkStatus.running, consecutiveRejected: 3)),
    );
    expect(find.text(_weakGps), findsOneWidget);
  });

  testWidgets('weak GPS banner clears after an accepted reading', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [walkControllerProvider.overrideWith(_TestController.new)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: asfTheme(),
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) =>
                  StatusBanner(walk: ref.watch(walkControllerProvider)),
            ),
          ),
        ),
      ),
    );
    final controller =
        container.read(walkControllerProvider.notifier) as _TestController;

    controller.set(
      const WalkState(status: WalkStatus.running, consecutiveRejected: 3),
    );
    await tester.pump();
    expect(find.text(_weakGps), findsOneWidget);

    controller.set(const WalkState(status: WalkStatus.running, saved: 1));
    await tester.pump();
    expect(find.text(_weakGps), findsNothing);
  });
}
