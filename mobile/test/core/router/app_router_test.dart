import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/app.dart';
import 'package:mobile/core/router/app_router.dart';
import 'package:mobile/core/services/permission_service.dart';
import 'package:mobile/core/theme/motion.dart';
import 'package:mobile/features/map/presentation/map_screen.dart';
import 'package:mobile/features/scan3d/data/ar_channel.dart';
import 'package:mobile/features/scan3d/data/ar_providers.dart';
import 'package:mobile/features/scan3d/presentation/scan_screen.dart';
import 'package:mobile/features/settings/presentation/permission_onboarding_screen.dart';
import 'package:mobile/features/settings/presentation/settings_screen.dart';
import 'package:mobile/features/spots/presentation/quick_pin_screen.dart';
import 'package:mobile/features/spots/presentation/spot_detail_screen.dart';
import 'package:mobile/features/storage/presentation/storage_screen.dart';
import 'package:mobile/features/viewer/presentation/viewer_screen.dart';
import 'package:mobile/features/walk/presentation/walk_screen.dart';

// Routes are identified by their screen widget type, never by title text,
// so screens can restyle their headers without touching this test.

Future<ProviderContainer> pumpApp(
  WidgetTester tester, {
  required Future<bool> Function() granted,
}) async {
  final container = ProviderContainer(
    overrides: [
      requiredPermissionsGrantedProvider.overrideWith((ref) => granted()),
      arChannelProvider.overrideWithValue(FakeArChannel()),
      aeroMotionEnabledProvider.overrideWithValue(false),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const AsfApp()),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  const routes = <String, Type>{
    '/walk': WalkScreen,
    '/pin': QuickPinScreen,
    '/spot/abc': SpotDetailScreen,
    '/scan': ScanScreen,
    '/viewer/42': ViewerScreen,
    '/storage': StorageScreen,
    '/settings': SettingsScreen,
  };

  testWidgets('starts on the map when permissions are granted', (tester) async {
    await pumpApp(tester, granted: () async => true);
    expect(find.byType(MapScreen), findsOneWidget);
  });

  for (final entry in routes.entries) {
    testWidgets('navigates to ${entry.key}', (tester) async {
      final container = await pumpApp(tester, granted: () async => true);
      container.read(appRouterProvider).go(entry.key);
      await tester.pumpAndSettle();
      expect(find.byType(entry.value), findsOneWidget);
      expect(find.byType(MapScreen), findsNothing);
    });
  }

  testWidgets('passes path parameters to detail and viewer', (tester) async {
    final container = await pumpApp(tester, granted: () async => true);
    final router = container.read(appRouterProvider);
    router.go(AppRoutes.spot('abc'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SpotDetailScreen>(find.byType(SpotDetailScreen)).id,
      'abc',
    );
    router.go(AppRoutes.viewerFor('xyz'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ViewerScreen>(find.byType(ViewerScreen)).spotId,
      'xyz',
    );
  });

  testWidgets('redirects to onboarding when permissions are missing', (
    tester,
  ) async {
    final container = await pumpApp(tester, granted: () async => false);
    expect(find.byType(PermissionOnboardingScreen), findsOneWidget);
    container.read(appRouterProvider).go('/walk');
    await tester.pumpAndSettle();
    expect(find.byType(PermissionOnboardingScreen), findsOneWidget);
    expect(find.byType(WalkScreen), findsNothing);
  });

  testWidgets('leaves onboarding once permissions are granted', (tester) async {
    var granted = false;
    final container = await pumpApp(tester, granted: () async => granted);
    expect(find.byType(PermissionOnboardingScreen), findsOneWidget);
    granted = true;
    container.invalidate(requiredPermissionsGrantedProvider);
    await tester.pumpAndSettle();
    expect(find.byType(MapScreen), findsOneWidget);
    expect(find.byType(PermissionOnboardingScreen), findsNothing);
  });

  testWidgets('sends granted users away from onboarding', (tester) async {
    final container = await pumpApp(tester, granted: () async => true);
    container.read(appRouterProvider).go(AppRoutes.onboarding);
    await tester.pumpAndSettle();
    expect(find.byType(MapScreen), findsOneWidget);
    expect(find.byType(PermissionOnboardingScreen), findsNothing);
  });

  testWidgets('shows no redirect while the permission check is pending', (
    tester,
  ) async {
    final pending = Completer<bool>();
    final container = ProviderContainer(
      overrides: [
        requiredPermissionsGrantedProvider.overrideWith(
          (ref) => pending.future,
        ),
        aeroMotionEnabledProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AsfApp()),
    );
    await tester.pump();
    expect(find.byType(MapScreen), findsOneWidget);
    expect(find.byType(PermissionOnboardingScreen), findsNothing);
    pending.complete(false);
    await tester.pumpAndSettle();
    expect(find.byType(PermissionOnboardingScreen), findsOneWidget);
  });
}
