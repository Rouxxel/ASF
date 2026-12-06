import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/router/app_router.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/widgets/gel_button.dart';
import 'package:mobile/features/scan3d/presentation/scan_controller.dart';
import 'package:mobile/features/scan3d/presentation/scan_screen.dart';
import 'package:mobile/features/sensing/domain/rolling_db_window.dart';
import 'package:mobile/features/sensing/presentation/live_meter.dart';

class FakeScanController extends ScanController {
  FakeScanController(this.initial, {this.stopResult = ScanStopResult.finished});

  final ScanState initial;
  ScanStopResult stopResult;
  int startCalls = 0;
  int stopCalls = 0;
  int discardCalls = 0;
  int resetCalls = 0;

  @override
  ScanState build() => initial;

  @override
  Future<void> checkSupport() async {}

  @override
  Future<void> start() async => startCalls++;

  @override
  Future<ScanStopResult> stop() async {
    stopCalls++;
    return stopResult;
  }

  @override
  Future<void> discard() async => discardCalls++;

  @override
  void reset() => resetCalls++;
}

Future<FakeScanController> pump(
  WidgetTester tester,
  ScanState state, {
  ScanStopResult stopResult = ScanStopResult.finished,
}) async {
  final fake = FakeScanController(state, stopResult: stopResult);
  final router = GoRouter(
    initialLocation: AppRoutes.scan,
    routes: [
      GoRoute(path: AppRoutes.scan, builder: (_, _) => const ScanScreen()),
      GoRoute(
        path: AppRoutes.quickPin,
        builder: (_, _) => const Scaffold(body: Text('pin page')),
      ),
      GoRoute(
        path: AppRoutes.map,
        builder: (_, _) => const Scaffold(body: Text('map page')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        scanControllerProvider.overrideWith(() => fake),
        liveDbStatsProvider.overrideWith(
          (ref) => Stream.value(const DbStats(leq: 61.2, min: 50, max: 70)),
        ),
      ],
      child: MaterialApp.router(theme: asfTheme(), routerConfig: router),
    ),
  );
  await tester.pump();
  await tester.pump();
  return fake;
}

GelButton gel(WidgetTester tester, String label) =>
    tester.widget<GelButton>(find.widgetWithText(GelButton, label));

void main() {
  testWidgets('shows progress while checking support', (tester) async {
    await pump(tester, const ScanState());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('unsupported: scan disabled and pin fallback shown', (
    tester,
  ) async {
    await pump(tester, const ScanState(status: ScanStatus.unsupported));
    expect(gel(tester, 'Scan Spot').onPressed, isNull);
    await tester.tap(find.text('Photo + 2D Acoustic Pin'));
    await tester.pumpAndSettle();
    expect(find.text('pin page'), findsOneWidget);
  });

  testWidgets('ready: tapping Scan Spot starts the controller', (tester) async {
    final fake = await pump(tester, const ScanState(status: ScanStatus.ready));
    await tester.tap(find.text('Scan Spot'));
    await tester.pump();
    expect(fake.startCalls, 1);
  });

  testWidgets('scanning: shows countdown, dB, points and stops', (
    tester,
  ) async {
    final fake = await pump(
      tester,
      const ScanState(
        status: ScanStatus.scanning,
        elapsed: Duration(seconds: 40),
        pointCount: 1234,
      ),
    );
    expect(find.text('20s'), findsOneWidget);
    expect(find.text('1234 points'), findsOneWidget);
    expect(find.byType(LiveMeter), findsOneWidget);
    expect(find.text('61'), findsOneWidget);
    await tester.tap(find.text('Stop'));
    await tester.pump();
    expect(fake.stopCalls, 1);
    expect(fake.discardCalls, 0);
  });

  testWidgets('early stop asks to discard and then discards', (tester) async {
    final fake = await pump(
      tester,
      const ScanState(
        status: ScanStatus.scanning,
        elapsed: Duration(seconds: 5),
      ),
      stopResult: ScanStopResult.needsDiscardConfirmation,
    );
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    expect(find.text('Discard this scan?'), findsOneWidget);
    await tester.tap(find.text('Keep scanning'));
    await tester.pumpAndSettle();
    expect(fake.discardCalls, 0);

    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(fake.discardCalls, 1);
  });

  testWidgets('finalizing shows progress text', (tester) async {
    await pump(tester, const ScanState(status: ScanStatus.finalizing));
    expect(find.text('Saving your scan...'), findsOneWidget);
  });

  testWidgets('saved: confirmation and button to the map', (tester) async {
    await pump(
      tester,
      const ScanState(status: ScanStatus.saved, savedSpotId: 3),
    );
    expect(find.text('Scan saved'), findsOneWidget);
    await tester.tap(find.text('Show on map'));
    await tester.pumpAndSettle();
    expect(find.text('map page'), findsOneWidget);
  });

  testWidgets('failed: shows the failure message and retries', (tester) async {
    final fake = await pump(
      tester,
      const ScanState(status: ScanStatus.failed, failure: ScanFailure.weakGps),
    );
    expect(find.text(failureMessage(ScanFailure.weakGps)), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(fake.resetCalls, 1);
  });

  test('every failure has its own message', () {
    final messages = {for (final f in ScanFailure.values) failureMessage(f)};
    expect(messages.length, ScanFailure.values.length);
  });
}
