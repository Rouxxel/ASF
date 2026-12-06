import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/router/app_router.dart';
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/motion.dart';
import 'package:mobile/core/theme/widgets/aero_background.dart';
import 'package:mobile/core/theme/widgets/aero_hardware_key.dart';
import 'package:mobile/core/theme/widgets/aero_lcd_display.dart';
import 'package:mobile/core/theme/widgets/aero_top_bar.dart';
import 'package:mobile/features/scan3d/presentation/scan_controller.dart';
import 'package:mobile/features/scan3d/presentation/scan_screen.dart';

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

  /// Moves the fake to [next], as the real controller would during a scan.
  void emit(ScanState next) => state = next;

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

  /// Counts the call and behaves like the real reset.
  @override
  void reset() {
    resetCalls++;
    if (state.status == ScanStatus.saved || state.status == ScanStatus.failed) {
      state = const ScanState(status: ScanStatus.ready);
    }
  }
}

late GoRouter router;

Future<FakeScanController> pump(
  WidgetTester tester,
  ScanState state, {
  ScanStopResult stopResult = ScanStopResult.finished,
  double textScale = 1,
  bool settle = true,
}) async {
  final fake = FakeScanController(state, stopResult: stopResult);
  router = GoRouter(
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
        aeroMotionEnabledProvider.overrideWithValue(false),
      ],
      child: MaterialApp.router(
        theme: asfTheme(),
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pump();
    await tester.pump();
  }
  return fake;
}

/// Pumps the screen on a running scan, then lets it finish in [finished].
Future<FakeScanController> pumpFinished(
  WidgetTester tester,
  ScanState finished, {
  double textScale = 1,
}) async {
  final fake = await pump(
    tester,
    const ScanState(status: ScanStatus.scanning),
    textScale: textScale,
  );
  fake.emit(finished);
  await tester.pump();
  return fake;
}

AeroHardwareKey hardwareKey(WidgetTester tester, String label) =>
    tester.widget<AeroHardwareKey>(find.widgetWithText(AeroHardwareKey, label));

void main() {
  testWidgets('uses the hardware header and the Aero background', (
    tester,
  ) async {
    await pump(tester, const ScanState(status: ScanStatus.ready));
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(AeroTopBar), findsOneWidget);
    expect(find.text('SPOT SCANNER'), findsOneWidget);
    expect(find.byType(AeroBackground), findsOneWidget);
    expect(find.text('STANDBY'), findsOneWidget);
  });

  testWidgets('shows progress while checking support', (tester) async {
    await pump(tester, const ScanState());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('unsupported: scan disabled and pin fallback shown', (
    tester,
  ) async {
    await pump(tester, const ScanState(status: ScanStatus.unsupported));
    expect(hardwareKey(tester, ScanScreen.scanLabel).onPressed, isNull);
    await tester.tap(find.text('Photo + 2D Acoustic Pin'));
    await tester.pumpAndSettle();
    expect(find.text('pin page'), findsOneWidget);
  });

  testWidgets('ready: tapping Scan Spot starts the controller', (tester) async {
    final fake = await pump(tester, const ScanState(status: ScanStatus.ready));
    await tester.tap(find.text(ScanScreen.scanLabel));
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
        currentDb: 61.2,
      ),
    );
    expect(find.text('SCANNING'), findsOneWidget);
    expect(find.text('20s'), findsOneWidget);
    expect(find.byType(AeroLcdDisplay), findsNWidgets(2));
    expect(find.text('1234'), findsOneWidget);
    expect(find.text('61'), findsOneWidget);
    await tester.tap(find.text(ScanScreen.stopLabel));
    await tester.pump();
    expect(fake.stopCalls, 1);
    expect(fake.discardCalls, 0);
  });

  testWidgets('scanning: dB readout shows a placeholder before the first '
      'level', (tester) async {
    await pump(tester, const ScanState(status: ScanStatus.scanning));
    expect(find.text('--'), findsOneWidget);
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
    await tester.tap(find.text(ScanScreen.stopLabel));
    await tester.pumpAndSettle();
    expect(find.text('Discard this scan?'), findsOneWidget);
    await tester.tap(find.text('Keep scanning'));
    await tester.pumpAndSettle();
    expect(fake.discardCalls, 0);

    await tester.tap(find.text(ScanScreen.stopLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(fake.discardCalls, 1);
  });

  testWidgets('finalizing shows progress text', (tester) async {
    await pump(tester, const ScanState(status: ScanStatus.finalizing));
    expect(find.text('Saving your scan...'), findsOneWidget);
    expect(find.text('SAVING'), findsOneWidget);
  });

  testWidgets('saved: confirmation and button to the map', (tester) async {
    final fake = await pumpFinished(
      tester,
      const ScanState(status: ScanStatus.saved, savedSpotId: 3),
    );
    expect(find.text('Scan saved'), findsOneWidget);
    expect(fake.resetCalls, 0);
    await tester.tap(find.text('Show on map'));
    await tester.pumpAndSettle();
    expect(find.text('map page'), findsOneWidget);
  });

  testWidgets('failed: shows the failure message and retries', (tester) async {
    final fake = await pumpFinished(
      tester,
      const ScanState(status: ScanStatus.failed, failure: ScanFailure.weakGps),
    );
    expect(find.text(failureMessage(ScanFailure.weakGps)), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(fake.resetCalls, 1);
    expect(find.text(ScanScreen.scanLabel), findsOneWidget);
  });

  testWidgets('reopening after a saved scan shows the ready state', (
    tester,
  ) async {
    final fake = await pumpFinished(
      tester,
      const ScanState(status: ScanStatus.saved, savedSpotId: 3),
    );
    expect(find.text('Scan saved'), findsOneWidget);

    router.go(AppRoutes.map);
    await tester.pumpAndSettle();
    router.go(AppRoutes.scan);
    await tester.pumpAndSettle();

    expect(fake.resetCalls, 1);
    expect(find.text('Scan saved'), findsNothing);
    expect(hardwareKey(tester, ScanScreen.scanLabel).onPressed, isNotNull);
  });

  testWidgets('opening on a saved scan never shows the old result', (
    tester,
  ) async {
    final fake = await pump(
      tester,
      const ScanState(status: ScanStatus.saved, savedSpotId: 3),
      settle: false,
    );
    expect(find.text('Scan saved'), findsNothing);
    expect(find.text(ScanScreen.scanLabel), findsOneWidget);
    await tester.pump();
    expect(fake.resetCalls, 1);
    expect(fake.state.status, ScanStatus.ready);
    expect(find.text(ScanScreen.scanLabel), findsOneWidget);
  });

  testWidgets('opening on a failed scan resets to ready', (tester) async {
    final fake = await pump(
      tester,
      const ScanState(
        status: ScanStatus.failed,
        failure: ScanFailure.channelError,
      ),
    );
    expect(fake.resetCalls, 1);
    expect(find.text(failureMessage(ScanFailure.channelError)), findsNothing);
    expect(find.text(ScanScreen.scanLabel), findsOneWidget);
  });

  test('every failure has its own message', () {
    final messages = {for (final f in ScanFailure.values) failureMessage(f)};
    expect(messages.length, ScanFailure.values.length);
  });

  group('layout at 1.3x text scale', () {
    const sizes = {'portrait': Size(320, 640), 'landscape': Size(640, 320)};
    const direct = <String, ScanState>{
      'checking': ScanState(),
      'unsupported': ScanState(status: ScanStatus.unsupported),
      'ready': ScanState(status: ScanStatus.ready),
      'scanning': ScanState(
        status: ScanStatus.scanning,
        elapsed: Duration(seconds: 12),
        pointCount: 987654,
        currentDb: 88.4,
      ),
      'finalizing': ScanState(status: ScanStatus.finalizing),
    };
    const finished = <String, ScanState>{
      'saved': ScanState(
        status: ScanStatus.saved,
        savedSpotId: 1,
        lowBatteryStop: true,
      ),
      'failed': ScanState(
        status: ScanStatus.failed,
        failure: ScanFailure.microphoneUnavailable,
      ),
    };

    for (final size in sizes.entries) {
      for (final entry in {...direct, ...finished}.entries) {
        testWidgets('${entry.key} has no overflow in ${size.key}', (
          tester,
        ) async {
          tester.view.physicalSize = size.value;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          if (finished.containsKey(entry.key)) {
            await pumpFinished(tester, entry.value, textScale: 1.3);
          } else {
            await pump(tester, entry.value, textScale: 1.3);
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
