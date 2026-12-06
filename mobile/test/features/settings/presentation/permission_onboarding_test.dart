import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/services/permission_service.dart';
import 'package:mobile/core/theme/motion.dart';
import 'package:mobile/core/theme/widgets/aero_background.dart';
import 'package:mobile/core/theme/widgets/aero_top_bar.dart';
import 'package:mobile/features/settings/presentation/permission_onboarding_screen.dart';

class _FakePermissionService implements PermissionService {
  _FakePermissionService({required this.grant});

  final bool grant;
  final requested = <AppPermission>[];
  int settingsOpened = 0;

  @override
  Future<bool> isGranted(AppPermission permission) async => false;

  @override
  Future<bool> request(AppPermission permission) async {
    requested.add(permission);
    return grant;
  }

  @override
  Future<bool> openSettings() async {
    settingsOpened++;
    return true;
  }
}

Future<void> _pump(WidgetTester tester, _FakePermissionService service) async {
  final router = GoRouter(
    initialLocation: '/onboarding',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('Home')),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (_, _) => const PermissionOnboardingScreen(),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        permissionServiceProvider.overrideWithValue(service),
        aeroMotionEnabledProvider.overrideWithValue(false),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pump();
}

void _setSurface(WidgetTester tester, Size size, {double textScale = 1.3}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  testWidgets('explains why permissions are needed', (tester) async {
    await _pump(tester, _FakePermissionService(grant: true));

    expect(find.textContaining('No audio is recorded or stored'), findsOne);
    expect(find.textContaining('Nothing is uploaded'), findsOne);
    expect(find.text('Open settings'), findsNothing);
  });

  testWidgets('uses the Aero header, background, brand mark and LED icons', (
    tester,
  ) async {
    await _pump(tester, _FakePermissionService(grant: true));

    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(AeroTopBar), findsOneWidget);
    expect(find.text('WELCOME'), findsOneWidget);
    expect(find.byType(AeroBackground), findsOneWidget);
    expect(find.byKey(PermissionOnboardingScreen.brandMarkKey), findsOne);
    expect(find.byKey(PermissionOnboardingScreen.microphoneLedKey), findsOne);
    expect(find.byKey(PermissionOnboardingScreen.locationLedKey), findsOne);
  });

  testWidgets('Grant requests permissions and navigates to / when granted', (
    tester,
  ) async {
    final service = _FakePermissionService(grant: true);
    await _pump(tester, service);

    await tester.tap(find.text('Grant permissions'));
    await tester.pumpAndSettle();

    expect(
      service.requested,
      containsAll([AppPermission.microphone, AppPermission.location]),
    );
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('denied state shows the open-settings button', (tester) async {
    final service = _FakePermissionService(grant: false);
    await _pump(tester, service);

    await tester.tap(find.text('Grant permissions'));
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsNothing);
    expect(find.text('Open settings'), findsOneWidget);
    expect(find.text('DENIED'), findsOneWidget);

    await tester.tap(find.text('Open settings'));
    await tester.pump();
    expect(service.settingsOpened, 1);
  });

  for (final size in const [Size(320, 640), Size(640, 320)]) {
    final name = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('no overflow at $name with 1.3x text', (tester) async {
      _setSurface(tester, size);
      await _pump(tester, _FakePermissionService(grant: true));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(AppBar), findsNothing);
    });

    testWidgets('no overflow in the denied state at $name with 1.3x text', (
      tester,
    ) async {
      _setSurface(tester, size);
      final service = _FakePermissionService(grant: false);
      await _pump(tester, service);

      await tester.ensureVisible(find.text('Grant permissions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grant permissions'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(service.requested, isNotEmpty);
      expect(find.text('Open settings'), findsOneWidget);
      await tester.ensureVisible(find.text('Open settings'));
      await tester.pumpAndSettle();
      expect(find.text('Open settings').hitTestable(), findsOneWidget);
    });
  }
}
