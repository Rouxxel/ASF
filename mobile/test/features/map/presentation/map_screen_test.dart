import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/router/app_router.dart';
import 'package:mobile/core/theme/motion.dart';
import 'package:mobile/core/theme/widgets/aero_orb_button.dart';
import 'package:mobile/core/theme/widgets/aero_segmented_switch.dart';
import 'package:mobile/core/theme/widgets/aero_top_bar.dart';
import 'package:mobile/core/services/permission_service.dart';
import 'package:mobile/features/map/data/readings_query.dart';
import 'package:mobile/features/map/presentation/filter_sheet.dart';
import 'package:mobile/features/map/presentation/heatmap_blob_layer.dart';
import 'package:mobile/features/map/presentation/heatmap_layer.dart';
import 'package:mobile/features/map/presentation/map_providers.dart';
import 'package:mobile/features/map/presentation/map_screen.dart';
import 'package:mobile/features/map/presentation/spot_markers_layer.dart';
import 'package:mobile/features/sensing/data/location_providers.dart';
import 'package:mobile/features/sensing/data/location_service.dart';
import 'package:mobile/features/settings/data/settings_repository.dart';
import 'package:mobile/features/spots/data/spot_providers.dart';
import 'package:mobile/features/walk/presentation/walk_controller.dart';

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

class _FakeWalkController extends WalkController {
  _FakeWalkController(this.initial);
  final WalkState initial;

  @override
  WalkState build() => initial;
}

/// In-memory layer mode, so map tests never touch shared preferences.
class _FakeMapLayerMode extends MapLayerModeNotifier {
  _FakeMapLayerMode(this.initial);
  final MapLayerMode initial;

  @override
  Future<MapLayerMode> build() async => initial;

  @override
  Future<void> setMode(MapLayerMode mode) async => state = AsyncData(mode);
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
  WalkState walk = const WalkState(),
  MapLayerMode layerMode = MapLayerMode.both,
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
        walkControllerProvider.overrideWith(() => _FakeWalkController(walk)),
        aeroMotionEnabledProvider.overrideWithValue(false),
        mapLayerModeProvider.overrideWith(() => _FakeMapLayerMode(layerMode)),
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

  testWidgets('uses the hardware header instead of an AppBar', (tester) async {
    await pumpMap(tester);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(AeroTopBar), findsOneWidget);
    expect(find.text('MAP RADAR'), findsOneWidget);
    expect(find.byKey(AeroTopBar.badgeKey), findsOneWidget);
  });

  group('status LED', () {
    testWidgets('shows GPS LOCK once a fix is available', (tester) async {
      await pumpMap(tester);
      expect(find.text('GPS LOCK'), findsOneWidget);
    });

    testWidgets('shows a dim NO GPS without a fix', (tester) async {
      await pumpMap(tester, granted: false);
      expect(find.text('NO GPS'), findsOneWidget);
      final led = tester.widget<AeroStatusLed>(find.byType(AeroStatusLed));
      expect(led.active, isFalse);
    });

    testWidgets('shows MIC LIVE while a walk runs', (tester) async {
      await pumpMap(tester, walk: const WalkState(status: WalkStatus.running));
      expect(find.text('MIC LIVE'), findsOneWidget);
      expect(find.text('GPS LOCK'), findsNothing);
    });

    testWidgets('shows PAUSED while a walk is paused', (tester) async {
      await pumpMap(tester, walk: const WalkState(status: WalkStatus.paused));
      expect(find.text('PAUSED'), findsOneWidget);
    });
  });

  const labels = ['Filters', 'Walk', 'Pin', 'Scan', 'Storage', 'Settings'];

  Future<void> pumpAt(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await pumpMap(tester);
  }

  void expectNoOverlap(WidgetTester tester) {
    final dock = tester.getRect(find.byKey(MapScreen.dockKey));
    for (final key in [MapScreen.attributionKey, MapScreen.centerKeyKey]) {
      final rect = tester.getRect(find.byKey(key));
      expect(rect.overlaps(dock), isFalse, reason: '$key overlaps the dock');
    }
    final layerSwitch = tester.getRect(find.byKey(MapScreen.layerSwitchKey));
    final topBar = tester.getRect(find.byType(AeroTopBar));
    for (final (name, rect) in [
      ('top bar', topBar),
      ('dock', dock),
      ('attribution', tester.getRect(find.byKey(MapScreen.attributionKey))),
      ('center key', tester.getRect(find.byKey(MapScreen.centerKeyKey))),
    ]) {
      expect(
        rect.overlaps(layerSwitch),
        isFalse,
        reason: 'layer switch overlaps the $name',
      );
    }
    final screen = Offset.zero & tester.view.physicalSize;
    for (final finder in [
      find.byKey(MapScreen.dockKey),
      find.byKey(MapScreen.attributionKey),
      find.byKey(MapScreen.centerKeyKey),
      find.byKey(MapScreen.layerSwitchKey),
    ]) {
      final rect = tester.getRect(finder);
      expect(screen.contains(rect.topLeft), isTrue);
      expect(screen.contains(rect.bottomRight - const Offset(1, 1)), isTrue);
    }
  }

  testWidgets('portrait: dock is a row below the attribution', (tester) async {
    await pumpAt(tester, const Size(320, 640));
    expect(tester.takeException(), isNull);
    final dock = tester.widget<AeroOrbDock>(find.byKey(MapScreen.dockKey));
    expect(dock.direction, Axis.horizontal);
    final tops = {
      for (final label in labels)
        tester.getTopLeft(find.byKey(ValueKey('action-$label'))).dy,
    };
    expect(tops, hasLength(1));
    expect(
      tester.getRect(find.byKey(MapScreen.attributionKey)).bottom,
      lessThanOrEqualTo(tester.getRect(find.byKey(MapScreen.dockKey)).top),
    );
    expectNoOverlap(tester);
  });

  testWidgets('landscape: dock is a rail on the right', (tester) async {
    await pumpAt(tester, const Size(640, 320));
    expect(tester.takeException(), isNull);
    final dock = tester.widget<AeroOrbDock>(find.byKey(MapScreen.dockKey));
    expect(dock.direction, Axis.vertical);
    final lefts = {
      for (final label in labels)
        tester.getTopLeft(find.byKey(ValueKey('action-$label'))).dx,
    };
    expect(lefts, hasLength(1));
    final sizes = {
      for (final label in labels)
        tester.getSize(find.byKey(ValueKey('action-$label'))),
    };
    expect(sizes, hasLength(1));
    final dockRect = tester.getRect(find.byKey(MapScreen.dockKey));
    expect(dockRect.right, greaterThan(640 - 40));
    expect(
      tester.getRect(find.byKey(MapScreen.attributionKey)).right,
      lessThanOrEqualTo(dockRect.left),
    );
    expectNoOverlap(tester);
  });

  group('layer switcher', () {
    const expected = {
      MapLayerMode.both: (blobs: true, dots: true),
      MapLayerMode.heatmap: (blobs: true, dots: false),
      MapLayerMode.dots: (blobs: false, dots: true),
      MapLayerMode.off: (blobs: false, dots: false),
    };

    void expectLayers(MapLayerMode mode) {
      final layers = expected[mode]!;
      expect(
        find.byType(HeatmapBlobLayer),
        layers.blobs ? findsOneWidget : findsNothing,
        reason: 'blob layer in $mode',
      );
      expect(
        find.byType(HeatmapLayer),
        layers.dots ? findsOneWidget : findsNothing,
        reason: 'dot layer in $mode',
      );
      expect(find.byType(SpotMarkersLayer), findsOneWidget);
    }

    for (final mode in MapLayerMode.values) {
      testWidgets('$mode shows exactly its layers', (tester) async {
        await pumpMap(tester, layerMode: mode);
        expectLayers(mode);
        expect(find.byKey(const ValueKey('location-marker')), findsOneWidget);
        final toggle = tester.widget<AeroSegmentedSwitch<MapLayerMode>>(
          find.byKey(MapScreen.layerSwitchKey),
        );
        expect(toggle.value, mode);
      });
    }

    testWidgets('shows the four labelled segments', (tester) async {
      await pumpMap(tester);
      for (final label in ['BOTH', 'HEATMAP', 'DOTS', 'OFF']) {
        expect(find.text(label), findsOneWidget);
      }
    });

    testWidgets('tapping a segment switches the layers', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpMap(tester);
      for (final mode in [
        MapLayerMode.off,
        MapLayerMode.dots,
        MapLayerMode.heatmap,
        MapLayerMode.both,
      ]) {
        await tester.tap(find.byKey(AeroSegmentedSwitch.segmentKey(mode)));
        await tester.pump();
        expectLayers(mode);
      }
    });

    testWidgets('portrait: sits below the top bar', (tester) async {
      await pumpAt(tester, const Size(320, 640));
      expect(tester.takeException(), isNull);
      final layerSwitch = tester.getRect(find.byKey(MapScreen.layerSwitchKey));
      expect(
        layerSwitch.top,
        greaterThanOrEqualTo(tester.getRect(find.byType(AeroTopBar)).bottom),
      );
      expect(
        layerSwitch.bottom,
        lessThanOrEqualTo(
          tester.getRect(find.byKey(MapScreen.centerKeyKey)).top,
        ),
      );
    });

    testWidgets('landscape: stays left of the rail, above the attribution', (
      tester,
    ) async {
      await pumpAt(tester, const Size(640, 320));
      expect(tester.takeException(), isNull);
      final layerSwitch = tester.getRect(find.byKey(MapScreen.layerSwitchKey));
      expect(
        layerSwitch.right,
        lessThanOrEqualTo(tester.getRect(find.byKey(MapScreen.dockKey)).left),
      );
      expect(
        layerSwitch.bottom,
        lessThanOrEqualTo(
          tester.getRect(find.byKey(MapScreen.attributionKey)).top,
        ),
      );
    });
  });
}
