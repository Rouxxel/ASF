import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/db/app_database.dart' as db;
import 'package:mobile/core/theme/asf_theme.dart';
import 'package:mobile/core/theme/motion.dart';
import 'package:mobile/core/theme/tokens.dart';
import 'package:mobile/core/theme/widgets/aero_background.dart';
import 'package:mobile/core/theme/widgets/aero_faceplate.dart';
import 'package:mobile/core/theme/widgets/aero_lcd_display.dart';
import 'package:mobile/core/theme/widgets/aero_rotary_knob.dart';
import 'package:mobile/core/theme/widgets/aero_spectrum_visualizer.dart';
import 'package:mobile/core/theme/widgets/aero_toggle.dart';
import 'package:mobile/core/theme/widgets/aero_top_bar.dart';
import 'package:mobile/features/sensing/data/audio_providers.dart';
import 'package:mobile/features/sensing/data/visualizer_providers.dart';
import 'package:mobile/features/sensing/domain/rolling_db_window.dart';
import 'package:mobile/features/sensing/presentation/live_meter.dart';
import 'package:mobile/features/settings/data/settings_repository.dart';
import 'package:mobile/features/walk/presentation/car_radio_deck.dart';
import 'package:mobile/features/walk/presentation/status_banner.dart';
import 'package:mobile/features/walk/presentation/walk_controller.dart';
import 'package:mobile/features/walk/presentation/walk_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _spectrumLevels = List<double>.generate(24, (i) => i / 23);
final _historyLevels = List<double>.filled(24, 0.25);

class FakeWalkController extends WalkController {
  FakeWalkController(this.initial);

  final WalkState initial;
  int starts = 0;
  int stops = 0;
  int pauses = 0;
  int resumes = 0;

  @override
  WalkState build() => initial;

  @override
  Future<void> start() async {
    starts++;
    state = WalkState(
      status: WalkStatus.running,
      sessionId: 1,
      startedAt: DateTime(2026, 1, 1, 12),
    );
  }

  @override
  Future<db.WalkSession?> stop() async {
    stops++;
    state = WalkState(saved: state.saved, rejected: state.rejected);
    return null;
  }

  @override
  void pause() {
    pauses++;
    super.pause();
  }

  @override
  void resume() {
    resumes++;
    super.resume();
  }
}

class _FakeSpectrum extends SpectrumBandsNotifier {
  @override
  List<double> build() => _spectrumLevels;
}

class _FakeHistory extends LevelHistoryNotifier {
  @override
  List<double> build() => _historyLevels;
}

Future<(FakeWalkController, ProviderContainer)> pumpWalk(
  WidgetTester tester, {
  WalkState initial = const WalkState(),
  DateTime Function()? clock,
  DbStats? stats,
  double? nowDb,
  Size size = const Size(400, 800),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final fake = FakeWalkController(initial);
  final container = ProviderContainer(
    overrides: [
      aeroMotionEnabledProvider.overrideWithValue(false),
      visualizerUpdateIntervalProvider.overrideWithValue(Duration.zero),
      walkControllerProvider.overrideWith(() => fake),
      liveDbStatsProvider.overrideWith(
        (ref) =>
            stats == null ? const Stream<DbStats>.empty() : Stream.value(stats),
      ),
      liveNowDbProvider.overrideWith(
        (ref) =>
            nowDb == null ? const Stream<double?>.empty() : Stream.value(nowDb),
      ),
      spectrumBandsProvider.overrideWith(_FakeSpectrum.new),
      levelHistoryProvider.overrideWith(_FakeHistory.new),
      if (clock != null) walkClockProvider.overrideWithValue(clock),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: asfTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const WalkScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (fake, container);
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

AeroSpectrumVisualizer visualizer(WidgetTester tester) =>
    tester.widget<AeroSpectrumVisualizer>(find.byType(AeroSpectrumVisualizer));

typedef KeyState = ({bool enabled, bool lit});

/// Reads whether the transport key [key] is enabled (semantics) and lit
/// (its LED strip shows a color instead of the dark off state).
KeyState keyState(WidgetTester tester, Key key) {
  final finder = find.byKey(key);
  final led = tester.widget<AnimatedContainer>(
    find.descendant(
      of: finder,
      matching: find.byKey(const ValueKey('aeroHardwareKeyLed')),
    ),
  );
  final color = (led.decoration! as BoxDecoration).color;
  final node = tester.getSemantics(finder);
  return (
    enabled: isSemantics(isEnabled: true).matches(node, <dynamic, dynamic>{}),
    lit: color != AsfColors.chromeDark,
  );
}

void expectKeys(
  WidgetTester tester, {
  required KeyState start,
  required KeyState pause,
  required KeyState stop,
}) {
  expect(find.text('START'), findsOneWidget);
  expect(find.text('PAUSE'), findsOneWidget);
  expect(find.text('STOP'), findsOneWidget);
  expect(keyState(tester, AeroCarRadioDeck.startKey), start, reason: 'START');
  expect(keyState(tester, AeroCarRadioDeck.pauseKey), pause, reason: 'PAUSE');
  expect(keyState(tester, AeroCarRadioDeck.stopKey), stop, reason: 'STOP');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('uses the hardware header bar and the Aero background', (
    tester,
  ) async {
    await pumpWalk(tester);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(AeroTopBar), findsOneWidget);
    expect(find.text('WALK RECEIVER'), findsOneWidget);
    expect(find.byType(AeroBackground), findsOneWidget);
    expect(find.byType(AeroCarRadioDeck), findsOneWidget);
    final led = tester.widget<AeroStatusLed>(find.byType(AeroStatusLed));
    expect(led.active, isFalse);
  });

  testWidgets('keys follow the latching state table', (tester) async {
    final semantics = tester.ensureSemantics();
    final (fake, _) = await pumpWalk(
      tester,
      clock: () => DateTime(2026, 1, 1, 12),
    );

    // Idle: START enabled and unlit; PAUSE and STOP disabled.
    expectKeys(
      tester,
      start: (enabled: true, lit: false),
      pause: (enabled: false, lit: false),
      stop: (enabled: false, lit: false),
    );
    await tapVisible(tester, find.byKey(AeroCarRadioDeck.pauseKey));
    await tapVisible(tester, find.byKey(AeroCarRadioDeck.stopKey));
    expect(fake.pauses, 0);
    expect(fake.stops, 0);

    // Running: START latched (lit, inert); PAUSE and STOP enabled.
    await tapVisible(tester, find.byKey(AeroCarRadioDeck.startKey));
    expect(fake.starts, 1);
    expect(find.text('MIC LIVE'), findsOneWidget);
    expectKeys(
      tester,
      start: (enabled: false, lit: true),
      pause: (enabled: true, lit: false),
      stop: (enabled: true, lit: false),
    );
    await tester.tap(
      find.byKey(AeroCarRadioDeck.startKey),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(fake.starts, 1, reason: 'a latched START is inert');

    // Paused: PAUSE and START both lit.
    await tapVisible(tester, find.byKey(AeroCarRadioDeck.pauseKey));
    expect(fake.pauses, 1);
    expect(find.text('PAUSED'), findsOneWidget);
    expectKeys(
      tester,
      start: (enabled: false, lit: true),
      pause: (enabled: true, lit: true),
      stop: (enabled: true, lit: false),
    );

    // PAUSE again resumes and unlatches PAUSE.
    await tapVisible(tester, find.byKey(AeroCarRadioDeck.pauseKey));
    expect(fake.resumes, 1);
    expect(find.text('MIC LIVE'), findsOneWidget);
    expectKeys(
      tester,
      start: (enabled: false, lit: true),
      pause: (enabled: true, lit: false),
      stop: (enabled: true, lit: false),
    );

    // STOP from running returns every key to idle.
    await tapVisible(tester, find.byKey(AeroCarRadioDeck.stopKey));
    expect(fake.stops, 1);
    expectKeys(
      tester,
      start: (enabled: true, lit: false),
      pause: (enabled: false, lit: false),
      stop: (enabled: false, lit: false),
    );
    semantics.dispose();
  });

  testWidgets('STOP from paused returns every key to idle', (tester) async {
    final semantics = tester.ensureSemantics();
    final (fake, _) = await pumpWalk(
      tester,
      initial: WalkState(
        status: WalkStatus.paused,
        sessionId: 1,
        startedAt: DateTime(2026, 1, 1, 12),
        pausedAt: DateTime(2026, 1, 1, 12, 5),
      ),
      clock: () => DateTime(2026, 1, 1, 12, 10),
    );
    expectKeys(
      tester,
      start: (enabled: false, lit: true),
      pause: (enabled: true, lit: true),
      stop: (enabled: true, lit: false),
    );
    await tapVisible(tester, find.byKey(AeroCarRadioDeck.stopKey));
    expect(fake.stops, 1);
    expectKeys(
      tester,
      start: (enabled: true, lit: false),
      pause: (enabled: false, lit: false),
      stop: (enabled: false, lit: false),
    );
    semantics.dispose();
  });

  testWidgets('low-battery pause lights PAUSE and tapping it pauses', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final (fake, container) = await pumpWalk(
      tester,
      initial: WalkState(
        status: WalkStatus.pausedLowBattery,
        sessionId: 1,
        startedAt: DateTime(2026, 1, 1, 12),
      ),
      clock: () => DateTime(2026, 1, 1, 12, 10),
    );
    expectKeys(
      tester,
      start: (enabled: false, lit: true),
      pause: (enabled: true, lit: true),
      stop: (enabled: true, lit: false),
    );
    await tapVisible(tester, find.byKey(AeroCarRadioDeck.pauseKey));
    expect(fake.pauses, 1);
    expect(fake.resumes, 0);
    expect(container.read(walkControllerProvider).status, WalkStatus.paused);
    expectKeys(
      tester,
      start: (enabled: false, lit: true),
      pause: (enabled: true, lit: true),
      stop: (enabled: true, lit: false),
    );
    semantics.dispose();
  });

  for (final (size, textScale) in const [
    (Size(400, 800), 1.0),
    (Size(800, 400), 1.0),
    (Size(1000, 1400), 1.0),
    (Size(320, 640), 1.3),
    (Size(640, 320), 1.3),
  ]) {
    testWidgets('deck rows keep their order and sizes at '
        '${size.width.toInt()}x${size.height.toInt()} '
        'with ${textScale}x text', (tester) async {
      await pumpWalk(tester, size: size, textScale: textScale);
      expect(tester.takeException(), isNull);
      Rect lcd(String label) =>
          tester.getRect(find.widgetWithText(AeroLcdDisplay, label));
      final now = lcd('NOW');
      final leq = lcd('LEQ');
      final minMax = lcd('MIN / MAX');
      final time = lcd('TIME');
      final knob = tester.getRect(find.byKey(AeroCarRadioDeck.knobKey));
      final start = tester.getRect(find.byKey(AeroCarRadioDeck.startKey));
      final pause = tester.getRect(find.byKey(AeroCarRadioDeck.pauseKey));
      final stop = tester.getRect(find.byKey(AeroCarRadioDeck.stopKey));

      // Row 1: NOW and LEQ side by side with equal widths.
      expect(now.top, moreOrLessEquals(leq.top));
      expect(now.right, lessThanOrEqualTo(leq.left));
      expect(now.width, moreOrLessEquals(leq.width));

      // Row 2: knob left of MIN / MAX above TIME, below row 1.
      final row1Bottom = now.bottom > leq.bottom ? now.bottom : leq.bottom;
      expect(knob.top, greaterThanOrEqualTo(row1Bottom));
      expect(minMax.top, greaterThanOrEqualTo(row1Bottom));
      expect(knob.right, lessThanOrEqualTo(minMax.left));
      expect(knob.right, lessThanOrEqualTo(time.left));
      expect(minMax.bottom, lessThanOrEqualTo(time.top));
      expect(time.left, moreOrLessEquals(minMax.left));
      expect(time.width, moreOrLessEquals(minMax.width));

      // Row 3: START alone across the key-row width, below row 2.
      final row2Bottom = knob.bottom > time.bottom ? knob.bottom : time.bottom;
      expect(start.top, greaterThanOrEqualTo(row2Bottom));
      expect(start.left, moreOrLessEquals(pause.left));
      expect(start.right, moreOrLessEquals(stop.right));
      expect(start.left, moreOrLessEquals(now.left));
      expect(start.right, moreOrLessEquals(leq.right));

      // Row 4: PAUSE and STOP side by side with equal widths, below START.
      expect(pause.top, greaterThanOrEqualTo(start.bottom));
      expect(pause.top, moreOrLessEquals(stop.top));
      expect(pause.right, lessThanOrEqualTo(stop.left));
      expect(pause.width, moreOrLessEquals(stop.width));
      expect(pause.width, lessThan(start.width / 2));
    });
  }

  testWidgets('shows saved and rejected counts from the controller', (
    tester,
  ) async {
    await pumpWalk(
      tester,
      initial: WalkState(
        status: WalkStatus.running,
        sessionId: 1,
        startedAt: DateTime(2026, 1, 1, 12),
        saved: 12,
        rejected: 3,
      ),
      clock: () => DateTime(2026, 1, 1, 12),
    );
    expect(find.text('12'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('SAVED'), findsOneWidget);
    expect(find.text('REJECTED'), findsOneWidget);
    final saved = tester.widget<AeroLcdDisplay>(
      find.widgetWithText(AeroLcdDisplay, 'SAVED'),
    );
    expect(saved.glowColor, AsfColors.phosphorEmerald);
    final rejected = tester.widget<AeroLcdDisplay>(
      find.widgetWithText(AeroLcdDisplay, 'REJECTED'),
    );
    expect(rejected.glowColor, AsfColors.crimsonPulse);
  });

  testWidgets('elapsed time ticks every second in monospace', (tester) async {
    final start = DateTime(2026, 1, 1, 12);
    var now = start;
    await pumpWalk(
      tester,
      initial: WalkState(
        status: WalkStatus.running,
        sessionId: 1,
        startedAt: start,
      ),
      clock: () => now,
    );
    expect(find.text('00:00:00'), findsOneWidget);

    now = start.add(const Duration(hours: 1, minutes: 2, seconds: 5));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('01:02:05'), findsOneWidget);
    final text = tester.widget<Text>(find.text('01:02:05'));
    expect(text.style?.fontFamily, asfMonoFamily);
  });

  testWidgets('timer freezes while paused', (tester) async {
    final start = DateTime(2026, 1, 1, 12);
    var now = start.add(const Duration(seconds: 10));
    await pumpWalk(
      tester,
      initial: WalkState(
        status: WalkStatus.running,
        sessionId: 1,
        startedAt: start,
      ),
      clock: () => now,
    );
    expect(find.text('00:00:10'), findsOneWidget);

    await tapVisible(tester, find.byKey(AeroCarRadioDeck.pauseKey));
    now = start.add(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('00:00:10'), findsOneWidget);
  });

  testWidgets('LEQ follows the live stats and is colored by level', (
    tester,
  ) async {
    await pumpWalk(
      tester,
      stats: const DbStats(leq: 84.6, min: 40.2, max: 91.4),
    );
    expect(find.text('85'), findsOneWidget);
    expect(find.text('40 / 91'), findsOneWidget);
    final leq = tester.widget<AeroLcdDisplay>(
      find.widgetWithText(AeroLcdDisplay, 'LEQ'),
    );
    expect(leq.glowColor, AsfColors.crimsonPulse);
    expect(vfdLevelColor(40), AsfColors.phosphorEmerald);
    expect(vfdLevelColor(60), AsfColors.amberPeak);
    expect(vfdLevelColor(80), AsfColors.crimsonPulse);
  });

  testWidgets('NOW shows the instant level next to LEQ with the same color '
      'rule', (tester) async {
    await pumpWalk(
      tester,
      stats: const DbStats(leq: 84.6, min: 40.2, max: 91.4),
      nowDb: 38.2,
    );
    expect(find.text('NOW'), findsOneWidget);
    expect(find.text('LEQ'), findsOneWidget);
    expect(find.text('38'), findsOneWidget);
    expect(find.text('85'), findsOneWidget);
    final now = tester.widget<AeroLcdDisplay>(
      find.widgetWithText(AeroLcdDisplay, 'NOW'),
    );
    expect(now.glowColor, vfdLevelColor(38.2));
    expect(now.glowColor, AsfColors.phosphorEmerald);
    final nowRect = tester.getRect(find.widgetWithText(AeroLcdDisplay, 'NOW'));
    final leqRect = tester.getRect(find.widgetWithText(AeroLcdDisplay, 'LEQ'));
    expect(nowRect.right, lessThanOrEqualTo(leqRect.left));
    expect(nowRect.top, moreOrLessEquals(leqRect.top));
  });

  testWidgets('NOW and LEQ show -- while idle', (tester) async {
    await pumpWalk(tester);
    final now = tester.widget<AeroLcdDisplay>(
      find.widgetWithText(AeroLcdDisplay, 'NOW'),
    );
    final leq = tester.widget<AeroLcdDisplay>(
      find.widgetWithText(AeroLcdDisplay, 'LEQ'),
    );
    expect(now.value, DeckVfdReadout.placeholder);
    expect(leq.value, DeckVfdReadout.placeholder);
    expect(now.glowColor, AsfColors.textMuted);
  });

  testWidgets('NOW shows -- before any sound energy', (tester) async {
    await pumpWalk(tester, nowDb: double.negativeInfinity);
    final now = tester.widget<AeroLcdDisplay>(
      find.widgetWithText(AeroLcdDisplay, 'NOW'),
    );
    expect(now.value, DeckVfdReadout.placeholder);
  });

  testWidgets('shows a message when the walk failed', (tester) async {
    await pumpWalk(
      tester,
      initial: const WalkState(
        status: WalkStatus.error,
        error: WalkError.permissionDenied,
      ),
    );
    expect(find.textContaining('permissions are required'), findsOneWidget);
    expect(find.text('START'), findsOneWidget);
  });

  testWidgets('shows the weak GPS strip above the deck', (tester) async {
    await pumpWalk(
      tester,
      initial: WalkState(
        status: WalkStatus.running,
        sessionId: 1,
        startedAt: DateTime(2026, 1, 1, 12),
        consecutiveRejected: 3,
      ),
      clock: () => DateTime(2026, 1, 1, 12),
    );
    final strip = find.text('Weak GPS signal');
    expect(strip, findsOneWidget);
    expect(
      tester.getBottomLeft(strip).dy,
      lessThan(tester.getTopLeft(find.byType(AeroCarRadioDeck)).dy),
    );
  });

  testWidgets('turning the knob updates and persists the calibration', (
    tester,
  ) async {
    final (_, container) = await pumpWalk(tester);
    final knob = find.byKey(AeroCarRadioDeck.knobKey);
    await tester.ensureVisible(knob);
    await tester.pumpAndSettle();
    // 50 px of the 200 px vertical extent is a quarter of the 20 dB range.
    final gesture = await tester.startGesture(tester.getCenter(knob));
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await gesture.moveBy(const Offset(0, -10));
      await tester.pump();
    }
    await gesture.up();
    await tester.pump(kDoubleTapTimeout);
    await tester.pumpAndSettle();

    expect(container.read(micCalibrationOffsetProvider).value, 5);
    expect(tester.widget<AeroRotaryKnob>(knob).value, 5);
    expect(find.text('+5.0 dB'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble(SettingsRepository.micCalibrationOffsetKey), 5);
  });

  testWidgets('double-tapping the knob resets the calibration', (tester) async {
    SharedPreferences.setMockInitialValues({
      SettingsRepository.micCalibrationOffsetKey: -2.0,
    });
    final (_, container) = await pumpWalk(tester);
    expect(container.read(micCalibrationOffsetProvider).value, -2);
    final knob = find.byKey(AeroCarRadioDeck.knobKey);
    await tester.ensureVisible(knob);
    await tester.pumpAndSettle();
    await tester.tap(knob);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(knob);
    await tester.pumpAndSettle();
    expect(container.read(micCalibrationOffsetProvider).value, 0);
  });

  testWidgets('mode toggle switches the visualizer input and persists it', (
    tester,
  ) async {
    final (_, container) = await pumpWalk(tester);
    expect(visualizer(tester).levels, _spectrumLevels);
    expect(
      tester.widget<AeroToggle>(find.byKey(WalkScreen.spectrumToggleKey)).value,
      isTrue,
    );

    await tapVisible(tester, find.byKey(WalkScreen.historyToggleKey));
    expect(
      container.read(visualizerModeProvider).value,
      VisualizerMode.levelHistory,
    );
    expect(visualizer(tester).levels, _historyLevels);
    expect(
      tester.widget<AeroToggle>(find.byKey(WalkScreen.historyToggleKey)).value,
      isTrue,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString(SettingsRepository.visualizerModeKey),
      VisualizerMode.levelHistory.name,
    );

    await tapVisible(tester, find.byKey(WalkScreen.spectrumToggleKey));
    expect(visualizer(tester).levels, _spectrumLevels);
    expect(
      prefs.getString(SettingsRepository.visualizerModeKey),
      VisualizerMode.spectrum.name,
    );
  });

  testWidgets('loads the stored visualizer mode', (tester) async {
    SharedPreferences.setMockInitialValues({
      SettingsRepository.visualizerModeKey: VisualizerMode.levelHistory.name,
    });
    await pumpWalk(tester);
    expect(visualizer(tester).levels, _historyLevels);
  });

  testWidgets('visualizer is idle unless the walk is running', (tester) async {
    await pumpWalk(tester, clock: () => DateTime(2026, 1, 1, 12));
    expect(visualizer(tester).idle, isTrue);

    await tapVisible(tester, find.byKey(AeroCarRadioDeck.startKey));
    expect(visualizer(tester).idle, isFalse);

    await tapVisible(tester, find.byKey(AeroCarRadioDeck.pauseKey));
    expect(visualizer(tester).idle, isTrue);
  });

  testWidgets('landscape puts the deck left and the visualizer right', (
    tester,
  ) async {
    await pumpWalk(tester, size: const Size(800, 400));
    final deck = tester.getRect(find.byType(AeroCarRadioDeck));
    final vis = tester.getRect(find.byType(AeroSpectrumVisualizer));
    expect(vis.left, greaterThanOrEqualTo(deck.right));
    final saved = tester.getRect(find.widgetWithText(AeroLcdDisplay, 'SAVED'));
    expect(saved.left, greaterThanOrEqualTo(deck.right));
  });

  for (final (size, textScale) in const [
    (Size(400, 800), 1.0),
    (Size(800, 400), 1.0),
    (Size(320, 640), 1.3),
    (Size(640, 320), 1.3),
  ]) {
    testWidgets('visualizer faceplate holds full-width toggles and the '
        'counters at ${size.width.toInt()}x${size.height.toInt()} '
        'with ${textScale}x text', (tester) async {
      await pumpWalk(
        tester,
        size: size,
        textScale: textScale,
        initial: WalkState(
          status: WalkStatus.running,
          sessionId: 1,
          startedAt: DateTime(2026, 1, 1, 12),
          saved: 12345,
          rejected: 678,
        ),
        clock: () => DateTime(2026, 1, 1, 12),
      );
      expect(tester.takeException(), isNull);
      final visFinder = find.byType(AeroSpectrumVisualizer);
      final faceplate = find
          .ancestor(of: visFinder, matching: find.byType(AeroFaceplate))
          .first;
      Finder inPanel(Finder finder) =>
          find.descendant(of: faceplate, matching: finder);
      final panel = tester.getRect(faceplate);
      final vis = tester.getRect(visFinder);
      final spectrum = tester.getRect(
        inPanel(find.byKey(WalkScreen.spectrumToggleKey)),
      );
      final history = tester.getRect(
        inPanel(find.byKey(WalkScreen.historyToggleKey)),
      );
      final saved = tester.getRect(
        inPanel(find.widgetWithText(AeroLcdDisplay, 'SAVED')),
      );
      final rejected = tester.getRect(
        inPanel(find.widgetWithText(AeroLcdDisplay, 'REJECTED')),
      );

      // Toggles: one row of two equal cells spanning the panel content.
      expect(spectrum.top, moreOrLessEquals(history.top, epsilon: 0.5));
      expect(spectrum.width, moreOrLessEquals(history.width, epsilon: 0.5));
      expect(spectrum.right, lessThan(history.left));
      expect(spectrum.left, moreOrLessEquals(vis.left, epsilon: 0.5));
      expect(history.right, moreOrLessEquals(vis.right, epsilon: 0.5));
      expect(
        spectrum.left - panel.left,
        moreOrLessEquals(panel.right - history.right, epsilon: 0.5),
      );
      expect(spectrum.bottom, lessThanOrEqualTo(vis.top));
      for (final label in ['SPECTRUM', 'HISTORY']) {
        final paragraph = tester.renderObject<RenderParagraph>(
          inPanel(find.text(label)),
        );
        expect(paragraph.didExceedMaxLines, isFalse, reason: label);
      }

      // Counters: below the visualizer, side by side, equal widths, inside
      // the faceplate.
      expect(saved.top, greaterThanOrEqualTo(vis.bottom));
      expect(saved.top, moreOrLessEquals(rejected.top, epsilon: 0.5));
      expect(saved.width, moreOrLessEquals(rejected.width, epsilon: 0.5));
      expect(saved.right, lessThan(rejected.left));
      expect(saved.left, moreOrLessEquals(vis.left, epsilon: 0.5));
      expect(rejected.right, moreOrLessEquals(vis.right, epsilon: 0.5));
      expect(saved.bottom, lessThanOrEqualTo(panel.bottom));
      expect(rejected.bottom, lessThanOrEqualTo(panel.bottom));
    });
  }

  for (final size in const [Size(320, 640), Size(640, 320)]) {
    for (final mode in const ['idle', 'paused', 'vehicle']) {
      testWidgets('no overflow at ${size.width.toInt()}x${size.height.toInt()} '
          'with 1.3x text ($mode)', (tester) async {
        await pumpWalk(
          tester,
          size: size,
          textScale: 1.3,
          stats: const DbStats(leq: 62.4, min: 48, max: 103),
          nowDb: 103.4,
          clock: () => DateTime(2026, 1, 1, 12, 34, 56),
          initial: mode != 'idle'
              ? WalkState(
                  status: mode == 'vehicle'
                      ? WalkStatus.pausedVehicle
                      : WalkStatus.paused,
                  sessionId: 1,
                  startedAt: DateTime(2026, 1, 1, 12),
                  pausedAt: DateTime(2026, 1, 1, 12, 34, 56),
                  saved: 12345,
                  rejected: 678,
                  consecutiveRejected: 3,
                )
              : const WalkState(
                  status: WalkStatus.error,
                  error: WalkError.storageFailed,
                ),
        );
        expect(tester.takeException(), isNull);
        if (mode == 'vehicle') {
          expect(find.text(StatusBanner.vehicleMessage), findsOneWidget);
        }
        await tester.ensureVisible(find.text('REJECTED'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(AeroSpectrumVisualizer), findsOneWidget);
      });
    }
  }

  testWidgets('START shows the vehicle warning once per walk', (tester) async {
    final (fake, _) = await pumpWalk(
      tester,
      clock: () => DateTime(2026, 1, 1, 12),
    );
    final warning = find.text(WalkScreen.startWarning);
    expect(warning, findsNothing);

    await tapVisible(tester, find.byKey(AeroCarRadioDeck.startKey));
    expect(warning, findsOneWidget);
    await tester.pump(WalkScreen.startWarningDuration);
    await tester.pumpAndSettle();
    expect(warning, findsNothing);

    // Pausing and resuming the same walk does not warn again.
    await tapVisible(tester, find.byKey(AeroCarRadioDeck.pauseKey));
    await tapVisible(tester, find.byKey(AeroCarRadioDeck.pauseKey));
    expect(fake.resumes, 1);
    expect(warning, findsNothing);

    // A new walk warns again.
    await tapVisible(tester, find.byKey(AeroCarRadioDeck.stopKey));
    await tapVisible(tester, find.byKey(AeroCarRadioDeck.startKey));
    expect(fake.starts, 2);
    expect(warning, findsOneWidget);
  });

  group('vehicle pause', () {
    final start = DateTime(2026, 1, 1, 12);
    WalkState vehicle() => WalkState(
      status: WalkStatus.pausedVehicle,
      sessionId: 1,
      startedAt: start,
      pausedAt: start.add(const Duration(seconds: 42)),
    );

    testWidgets('shows the banner and VEHICLE LED, lights PAUSE and freezes '
        'the timer', (tester) async {
      final semantics = tester.ensureSemantics();
      var now = start.add(const Duration(minutes: 1));
      await pumpWalk(tester, initial: vehicle(), clock: () => now);

      expect(
        find.text(
          'Moving faster than a bike: logging paused. '
          'GPS is unreliable at vehicle speed.',
        ),
        findsOneWidget,
      );
      expect(
        tester.getBottomLeft(find.text(StatusBanner.vehicleMessage)).dy,
        lessThan(tester.getTopLeft(find.byType(AeroCarRadioDeck)).dy),
      );
      final led = tester.widget<AeroStatusLed>(find.byType(AeroStatusLed));
      expect(led.label, 'VEHICLE');
      expect(led.active, isTrue);
      expect(find.text('PAUSED'), findsNothing);
      expectKeys(
        tester,
        start: (enabled: false, lit: true),
        pause: (enabled: true, lit: true),
        stop: (enabled: true, lit: false),
      );
      expect(visualizer(tester).idle, isTrue);

      expect(find.text('00:00:42'), findsOneWidget);
      now = start.add(const Duration(minutes: 5));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('00:00:42'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('PAUSE switches to a manual pause', (tester) async {
      final semantics = tester.ensureSemantics();
      final (fake, container) = await pumpWalk(
        tester,
        initial: vehicle(),
        clock: () => start.add(const Duration(minutes: 1)),
      );
      await tapVisible(tester, find.byKey(AeroCarRadioDeck.pauseKey));
      expect(fake.pauses, 1);
      expect(fake.resumes, 0);
      final walk = container.read(walkControllerProvider);
      expect(walk.status, WalkStatus.paused);
      expect(walk.pausedAt, vehicle().pausedAt);
      expect(find.text('PAUSED'), findsOneWidget);
      expect(find.text(StatusBanner.vehicleMessage), findsNothing);
      expectKeys(
        tester,
        start: (enabled: false, lit: true),
        pause: (enabled: true, lit: true),
        stop: (enabled: true, lit: false),
      );
      semantics.dispose();
    });

    testWidgets('STOP returns every key to idle', (tester) async {
      final semantics = tester.ensureSemantics();
      final (fake, _) = await pumpWalk(
        tester,
        initial: vehicle(),
        clock: () => start.add(const Duration(minutes: 1)),
      );
      await tapVisible(tester, find.byKey(AeroCarRadioDeck.stopKey));
      expect(fake.stops, 1);
      expect(find.text(StatusBanner.vehicleMessage), findsNothing);
      expectKeys(
        tester,
        start: (enabled: true, lit: false),
        pause: (enabled: false, lit: false),
        stop: (enabled: false, lit: false),
      );
      semantics.dispose();
    });
  });

  test('formatElapsed pads and clamps', () {
    expect(formatElapsed(Duration.zero), '00:00:00');
    expect(formatElapsed(const Duration(seconds: 3725)), '01:02:05');
    expect(formatElapsed(const Duration(seconds: -4)), '00:00:00');
  });
}
