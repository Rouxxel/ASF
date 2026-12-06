import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/app.dart';
import 'package:mobile/core/router/app_router.dart';
import 'package:mobile/core/services/permission_service.dart';
import 'package:mobile/features/scan3d/data/ar_channel.dart';
import 'package:mobile/features/scan3d/data/ar_providers.dart';

Future<ProviderContainer> pumpApp(
  WidgetTester tester, {
  required Future<bool> Function() granted,
}) async {
  final container = ProviderContainer(
    overrides: [
      requiredPermissionsGrantedProvider.overrideWith((ref) => granted()),
      arChannelProvider.overrideWithValue(FakeArChannel()),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const AsfApp()),
  );
  await tester.pumpAndSettle();
  return container;
}

Finder appBarTitle(String title) => find.widgetWithText(AppBar, title);

void main() {
  const routes = <String, String>{
    '/walk': 'Walk',
    '/pin': 'Quick pin',
    '/spot/abc': 'Spot',
    '/scan': '3D scan',
    '/viewer/42': '3D viewer',
    '/storage': 'Storage',
    '/settings': 'Settings',
  };

  testWidgets('starts on the map when permissions are granted', (tester) async {
    await pumpApp(tester, granted: () async => true);
    expect(appBarTitle('Map'), findsOneWidget);
  });

  for (final entry in routes.entries) {
    testWidgets('navigates to ${entry.key}', (tester) async {
      final container = await pumpApp(tester, granted: () async => true);
      container.read(appRouterProvider).go(entry.key);
      await tester.pumpAndSettle();
      expect(appBarTitle(entry.value), findsOneWidget);
    });
  }

  testWidgets('passes path parameters to detail and viewer', (tester) async {
    final container = await pumpApp(tester, granted: () async => true);
    final router = container.read(appRouterProvider);
    router.go(AppRoutes.spot('abc'));
    await tester.pumpAndSettle();
    expect(find.text('Spot not found'), findsOneWidget);
    router.go(AppRoutes.viewerFor('xyz'));
    await tester.pumpAndSettle();
    expect(appBarTitle('3D viewer'), findsOneWidget);
    expect(find.text('Spot not found'), findsOneWidget);
  });

  testWidgets('redirects to onboarding when permissions are missing', (
    tester,
  ) async {
    final container = await pumpApp(tester, granted: () async => false);
    expect(appBarTitle('Permissions'), findsOneWidget);
    container.read(appRouterProvider).go('/walk');
    await tester.pumpAndSettle();
    expect(appBarTitle('Permissions'), findsOneWidget);
    expect(appBarTitle('Walk'), findsNothing);
  });

  testWidgets('leaves onboarding once permissions are granted', (tester) async {
    var granted = false;
    final container = await pumpApp(tester, granted: () async => granted);
    expect(appBarTitle('Permissions'), findsOneWidget);
    granted = true;
    container.invalidate(requiredPermissionsGrantedProvider);
    await tester.pumpAndSettle();
    expect(appBarTitle('Map'), findsOneWidget);
  });

  testWidgets('sends granted users away from onboarding', (tester) async {
    final container = await pumpApp(tester, granted: () async => true);
    container.read(appRouterProvider).go(AppRoutes.onboarding);
    await tester.pumpAndSettle();
    expect(appBarTitle('Map'), findsOneWidget);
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
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AsfApp()),
    );
    await tester.pump();
    expect(appBarTitle('Map'), findsOneWidget);
    expect(appBarTitle('Permissions'), findsNothing);
    pending.complete(false);
    await tester.pumpAndSettle();
    expect(appBarTitle('Permissions'), findsOneWidget);
  });
}
