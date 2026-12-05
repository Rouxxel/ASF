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
}
