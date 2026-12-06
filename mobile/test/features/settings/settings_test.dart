import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/features/settings/data/settings_repository.dart';
import 'package:mobile/features/settings/presentation/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> pumpSettings(WidgetTester tester) async {
  final container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: SettingsScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('defaults to 1 GB', (tester) async {
    final container = await pumpSettings(tester);
    expect(container.read(storageThresholdBytesProvider).value, bytesPerGb);
    expect(find.text('✓ 1 GB'), findsOneWidget);
  });

  testWidgets('shows all options and loads a stored value', (tester) async {
    SharedPreferences.setMockInitialValues({
      SettingsRepository.storageThresholdKey: 2 * bytesPerGb,
    });
    await pumpSettings(tester);
    expect(find.text('500 MB'), findsOneWidget);
    expect(find.text('✓ 2 GB'), findsOneWidget);
    expect(find.text('5 GB'), findsOneWidget);
  });

  testWidgets('changing the threshold persists it', (tester) async {
    final container = await pumpSettings(tester);
    await tester.tap(find.byKey(ValueKey('threshold-${5 * bytesPerGb}')));
    await tester.pumpAndSettle();
    expect(container.read(storageThresholdBytesProvider).value, 5 * bytesPerGb);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getInt(SettingsRepository.storageThresholdKey),
      5 * bytesPerGb,
    );
  });

  testWidgets('shows the OpenStreetMap attribution and licenses entry', (
    tester,
  ) async {
    await pumpSettings(tester);
    expect(find.textContaining('© OpenStreetMap contributors'), findsOneWidget);
    expect(find.text('Open-source licenses'), findsOneWidget);
  });

  group('calibration offset and visualizer mode', () {
    ProviderContainer newContainer() {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      return container;
    }

    test('default to 0 dB and spectrum', () async {
      final container = newContainer();
      expect(await container.read(micCalibrationOffsetProvider.future), 0);
      expect(
        await container.read(visualizerModeProvider.future),
        VisualizerMode.spectrum,
      );
    });

    test('persist across a new container', () async {
      final first = newContainer();
      await first.read(micCalibrationOffsetProvider.future);
      await first.read(visualizerModeProvider.future);
      await first.read(micCalibrationOffsetProvider.notifier).setOffset(3.5);
      await first
          .read(visualizerModeProvider.notifier)
          .setMode(VisualizerMode.levelHistory);
      expect(first.read(micCalibrationOffsetProvider).value, 3.5);
      expect(
        first.read(visualizerModeProvider).value,
        VisualizerMode.levelHistory,
      );

      final second = newContainer();
      expect(await second.read(micCalibrationOffsetProvider.future), 3.5);
      expect(
        await second.read(visualizerModeProvider.future),
        VisualizerMode.levelHistory,
      );
    });

    test('offset is clamped to -10..+10 dB', () async {
      final container = newContainer();
      final notifier = container.read(micCalibrationOffsetProvider.notifier);
      await container.read(micCalibrationOffsetProvider.future);

      await notifier.setOffset(14);
      expect(container.read(micCalibrationOffsetProvider).value, 10);
      await notifier.setOffset(-25.3);
      expect(container.read(micCalibrationOffsetProvider).value, -10);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getDouble(SettingsRepository.micCalibrationOffsetKey), -10);
    });

    test('offset snaps to 0.5 dB steps', () {
      expect(normalizeMicCalibrationOffset(1.2), 1.0);
      expect(normalizeMicCalibrationOffset(1.3), 1.5);
      expect(normalizeMicCalibrationOffset(-2.74), -2.5);
      expect(normalizeMicCalibrationOffset(-2.76), -3.0);
      expect(normalizeMicCalibrationOffset(-0.1), 0);
      expect(normalizeMicCalibrationOffset(9.9), 10);
      expect(normalizeMicCalibrationOffset(double.nan), 0);
    });

    test('setter snaps before persisting', () async {
      final container = newContainer();
      await container.read(micCalibrationOffsetProvider.future);
      await container
          .read(micCalibrationOffsetProvider.notifier)
          .setOffset(2.2);
      expect(container.read(micCalibrationOffsetProvider).value, 2.0);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getDouble(SettingsRepository.micCalibrationOffsetKey), 2.0);
    });

    test('out-of-range or unknown stored values are normalized', () async {
      SharedPreferences.setMockInitialValues({
        SettingsRepository.micCalibrationOffsetKey: 42.0,
        SettingsRepository.visualizerModeKey: 'bogus',
      });
      final container = newContainer();
      expect(await container.read(micCalibrationOffsetProvider.future), 10);
      expect(
        await container.read(visualizerModeProvider.future),
        VisualizerMode.spectrum,
      );
    });
  });
}
