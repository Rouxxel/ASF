import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/router/app_router.dart';
import 'package:mobile/core/services/permission_service.dart';
import 'package:mobile/features/map/data/readings_query.dart';
import 'package:mobile/features/map/presentation/filter_sheet.dart';
import 'package:mobile/features/map/presentation/map_providers.dart';
import 'package:mobile/features/map/presentation/map_screen.dart';
import 'package:mobile/features/sensing/data/location_providers.dart';
import 'package:mobile/features/sensing/data/location_service.dart';
import 'package:mobile/features/spots/data/spot_providers.dart';

class _FakeSource implements LocationSource {
  _FakeSource({this.enabled = true});
  final bool enabled;

  @override
  Future<bool> isServiceEnabled() async => enabled;

  @override
  Future<LocationFix> currentPosition() async => LocationFix(
    latitude: 10,
    longitude: 20,
    accuracyMeters: 5,
    timestamp: DateTime(2026),
  );

  @override
  Stream<LocationFix> positions() => const Stream.empty();
}

class _FakePermissions implements PermissionService {
  _FakePermissions({this.granted = true});
  final bool granted;

  @override
  Future<bool> isGranted(AppPermission permission) async => granted;

  @override
  Future<bool> request(AppPermission permission) async => granted;

  @override
  Future<bool> openSettings() async => true;
}

Future<void> pumpMap(
  WidgetTester tester, {
  bool granted = true,
  bool serviceEnabled = true,
}) async {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const MapScreen()),
      for (final path in [
        AppRoutes.walk,
        AppRoutes.quickPin,
        AppRoutes.scan,
        AppRoutes.storage,
        AppRoutes.settings,
      ])
        GoRoute(
          path: path,
          builder: (_, _) => Scaffold(body: Text('page $path')),
        ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        readingsInBoundsProvider.overrideWith((ref, bounds) async => const []),
        spotsProvider.overrideWith((ref) => Stream.value(const [])),
        tileProviderProvider.overrideWithValue(BlankTileProvider()),
        locationSourceProvider.overrideWithValue(
          _FakeSource(enabled: serviceEnabled),
        ),
        permissionServiceProvider.overrideWithValue(
          _FakePermissions(granted: granted),
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('shows the map, attribution and action buttons', (tester) async {
    await pumpMap(tester);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text('\u00A9 OpenStreetMap contributors'), findsOneWidget);
    for (final label in ['Walk', 'Pin', 'Scan', 'Storage', 'Settings']) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('Filters button opens the filter sheet', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpMap(tester);
    expect(find.byType(FilterSheet), findsNothing);
    await tester.tap(find.byKey(const ValueKey('action-Filters')));
    await tester.pumpAndSettle();
    expect(find.byType(FilterSheet), findsOneWidget);
  });

  final routes = {
    'Walk': AppRoutes.walk,
    'Pin': AppRoutes.quickPin,
    'Scan': AppRoutes.scan,
    'Storage': AppRoutes.storage,
    'Settings': AppRoutes.settings,
  };
  for (final entry in routes.entries) {
    testWidgets('${entry.key} button navigates to ${entry.value}', (
      tester,
    ) async {
      await pumpMap(tester);
      await tester.tap(find.byKey(ValueKey('action-${entry.key}')));
      await tester.pumpAndSettle();
      expect(find.text('page ${entry.value}'), findsOneWidget);
    });
  }

  testWidgets('shows a location marker once a fix is available', (
    tester,
  ) async {
    await pumpMap(tester);
    expect(find.byKey(const ValueKey('location-marker')), findsOneWidget);
  });

  testWidgets('center button reports denied permission', (tester) async {
    await pumpMap(tester, granted: false);
    expect(find.byKey(const ValueKey('location-marker')), findsNothing);
    await tester.tap(find.byIcon(Icons.my_location));
    await tester.pump();
    await tester.pump();
    expect(find.text('Location permission is denied.'), findsOneWidget);
  });

  testWidgets('center button reports disabled location services', (
    tester,
  ) async {
    await pumpMap(tester, serviceEnabled: false);
    await tester.tap(find.byIcon(Icons.my_location));
    await tester.pump();
    await tester.pump();
    expect(find.text('Turn on location services.'), findsOneWidget);
  });

  testWidgets('action buttons share one width on a narrow, scaled screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await pumpMap(tester);
    expect(tester.takeException(), isNull);
    final widths = {
      for (final label in [
        'Filters',
        'Walk',
        'Pin',
        'Scan',
        'Storage',
        'Settings',
      ])
        tester.getSize(find.byKey(ValueKey('action-$label'))).width,
    };
    expect(widths, hasLength(1));
  });
}
