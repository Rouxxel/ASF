import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/services/permission_service.dart';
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
      overrides: [permissionServiceProvider.overrideWithValue(service)],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('explains why permissions are needed', (tester) async {
    await _pump(tester, _FakePermissionService(grant: true));

    expect(find.textContaining('No audio is recorded or stored'), findsOne);
    expect(find.textContaining('Nothing is uploaded'), findsOne);
    expect(find.text('Open settings'), findsNothing);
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

    await tester.tap(find.text('Open settings'));
    await tester.pump();
    expect(service.settingsOpened, 1);
  });
}
