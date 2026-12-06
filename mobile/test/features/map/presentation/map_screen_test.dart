import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/router/app_router.dart';
import 'package:mobile/core/theme/motion.dart';
import 'package:mobile/core/theme/tokens.dart';
import 'package:mobile/core/theme/widgets/aero_hardware_key.dart';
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
import 'package:mobile/features/sensing/data/motion_service.dart';
import 'package:mobile/features/settings/data/settings_repository.dart';
import 'package:mobile/features/spots/data/spot_providers.dart';
import 'package:mobile/features/walk/domain/path_distance.dart';
import 'package:mobile/features/walk/presentation/walk_controller.dart';

class FakeMapLocationSource implements LocationSource {
  FakeMapLocationSource({this.enabled = true}) {
    _fixes = StreamController<LocationFix>.broadcast(
      onListen: () => listens++,
      onCancel: () => cancels++,
    );
  }
  final bool enabled;
  late final StreamController<LocationFix> _fixes;

  /// How often the live stream gained its first listener / lost its last.
  int listens = 0;
  int cancels = 0;

  /// Timestamp of the latest fix; each fix advances it.
  DateTime clock = DateTime(2026);

  /// Position returned by the next one-shot request.
  LatLng oneShot = const LatLng(10, 20);

  bool get listening => _fixes.hasListener;

  /// Emits a fix [after] the previous one. The default 20 s gap restarts the
  /// smoother, so the marker shows the fix unchanged.
  void emit(
    double latitude,
    double longitude, {
    Duration after = const Duration(seconds: 20),
    double accuracy = 5,
    double? speedMps,
    double? speedAccuracyMps,
  }) {
    clock = clock.add(after);
    _fixes.add(
      LocationFix(
        latitude: latitude,
        longitude: longitude,
        accuracyMeters: accuracy,
        timestamp: clock,
        speedMps: speedMps,
        speedAccuracyMps: speedAccuracyMps,
      ),
    );
  }

  void fail(Object error) => _fixes.addError(error);

  @override
  Future<bool> isServiceEnabled() async => enabled;

  @override
  Future<LocationFix> currentPosition() async {
    clock = clock.add(const Duration(seconds: 1));
    return LocationFix(
      latitude: oneShot.latitude,
      longitude: oneShot.longitude,
      accuracyMeters: 5,
      timestamp: clock,
    );
  }

  @override
  Stream<LocationFix> positions() => _fixes.stream;
}

class FakeWalkController extends WalkController {
  FakeWalkController(this.initial);
  final WalkState initial;

  @override
  WalkState build() => initial;

  void set(WalkState next) => state = next;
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
  FakeMapLocationSource? source,
  FakeWalkController? walkController,
  MotionService? motion,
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
          source ?? FakeMapLocationSource(enabled: serviceEnabled),
        ),
        permissionServiceProvider.overrideWithValue(
          _FakePermissions(granted: granted),
        ),
        walkControllerProvider.overrideWith(
          () => walkController ?? FakeWalkController(walk),
        ),
        aeroMotionEnabledProvider.overrideWithValue(false),
        motionServiceProvider.overrideWithValue(
          motion ?? FakeMotionService(false),
        ),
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

    testWidgets('shows an amber VEHICLE while paused at vehicle speed', (
      tester,
    ) async {
      await pumpMap(
        tester,
        walk: const WalkState(status: WalkStatus.pausedVehicle),
      );
      expect(find.text('VEHICLE'), findsOneWidget);
      expect(find.text('PAUSED'), findsNothing);
      final led = tester.widget<AeroStatusLed>(find.byType(AeroStatusLed));
      expect(led.color, AsfColors.amberPeak);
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
    final topBar = tester.getRect(find.byType(AeroTopBar));
    for (final key in [MapScreen.attributionKey, MapScreen.centerKeyKey]) {
      final rect = tester.getRect(find.byKey(key));
      expect(rect.overlaps(dock), isFalse, reason: '$key overlaps the dock');
      expect(
        rect.overlaps(topBar),
        isFalse,
        reason: '$key overlaps the top bar',
      );
    }
    final screen = Offset.zero & tester.view.physicalSize;
    for (final finder in [
      find.byKey(MapScreen.dockKey),
      find.byKey(MapScreen.attributionKey),
      find.byKey(MapScreen.centerKeyKey),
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
      });
    }

    testWidgets('the map shows no layer switch', (tester) async {
      await pumpMap(tester);
      expect(find.byType(AeroSegmentedSwitch<MapLayerMode>), findsNothing);
      for (final label in ['BOTH', 'HEATMAP', 'DOTS', 'OFF']) {
        expect(find.text(label), findsNothing);
      }
    });

    testWidgets('the Filters sheet switches the layers live', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpMap(tester);
      await tester.tap(find.byKey(const ValueKey('action-Filters')));
      await tester.pumpAndSettle();
      expect(find.byKey(FilterSheet.layerSwitchKey), findsOneWidget);
      for (final mode in [
        MapLayerMode.off,
        MapLayerMode.dots,
        MapLayerMode.heatmap,
        MapLayerMode.both,
      ]) {
        await tester.tap(find.byKey(AeroSegmentedSwitch.segmentKey(mode)));
        await tester.pump();
        // The map behind the sheet stays built and follows the mode.
        expectLayers(mode);
      }
    });
  });
  group('live location', () {
    LatLng markerPoint(WidgetTester tester) {
      final layer = tester.widget<MarkerLayer>(
        find.ancestor(
          of: find.byKey(const ValueKey('location-marker')),
          matching: find.byType(MarkerLayer),
        ),
      );
      return layer.markers.single.point;
    }

    LatLng cameraCenter(WidgetTester tester) => tester
        .widget<FlutterMap>(find.byType(FlutterMap))
        .mapController!
        .camera
        .center;

    bool following(WidgetTester tester) => tester
        .widget<AeroHardwareKey>(find.byKey(MapScreen.centerKeyKey))
        .active;

    void expectNear(LatLng actual, LatLng expected) {
      expect(actual.latitude, closeTo(expected.latitude, 1e-6));
      expect(actual.longitude, closeTo(expected.longitude, 1e-6));
    }

    Future<void> emit(
      WidgetTester tester,
      FakeMapLocationSource source,
      double lat,
      double lng,
    ) async {
      source.emit(lat, lng);
      await tester.pump();
      await tester.pump();
    }

    testWidgets('the marker follows new fixes without pressing LOCATE', (
      tester,
    ) async {
      final source = FakeMapLocationSource();
      await pumpMap(tester, source: source);
      expectNear(markerPoint(tester), const LatLng(10, 20));
      await emit(tester, source, 10.001, 20.001);
      await emit(tester, source, 10.002, 20.002);
      expectNear(markerPoint(tester), const LatLng(10.002, 20.002));
    });

    testWidgets('after LOCATE new fixes move the camera; a drag stops that', (
      tester,
    ) async {
      final source = FakeMapLocationSource();
      await pumpMap(tester, source: source);
      await tester.tap(find.byKey(MapScreen.centerKeyKey));
      await tester.pump();
      await tester.pump();
      expect(following(tester), isTrue);

      await emit(tester, source, 10.001, 20.001);
      expectNear(cameraCenter(tester), const LatLng(10.001, 20.001));
      expectNear(markerPoint(tester), const LatLng(10.001, 20.001));

      await tester.dragFrom(const Offset(200, 300), const Offset(150, 40));
      await tester.pump(const Duration(seconds: 2));
      expect(following(tester), isFalse);

      // A nearby fix, so the marker stays inside the dragged view.
      final center = cameraCenter(tester);
      await emit(tester, source, 10.0012, 20.0012);
      expectNear(markerPoint(tester), const LatLng(10.0012, 20.0012));
      expectNear(cameraCenter(tester), center);
    });

    testWidgets('a follow move keeps the current zoom', (tester) async {
      final source = FakeMapLocationSource();
      await pumpMap(tester, source: source);
      await tester.tap(find.byKey(MapScreen.centerKeyKey));
      await tester.pump();
      await tester.pump();
      final controller = tester
          .widget<FlutterMap>(find.byType(FlutterMap))
          .mapController!;
      controller.move(controller.camera.center, 12);
      await tester.pump();
      await emit(tester, source, 10.001, 20.001);
      expect(controller.camera.zoom, 12);
      expectNear(controller.camera.center, const LatLng(10.001, 20.001));
    });

    testWidgets('the stream is cancelled when the screen is disposed', (
      tester,
    ) async {
      final source = FakeMapLocationSource();
      await pumpMap(tester, source: source);
      expect(source.listening, isTrue);
      await tester.pumpWidget(const SizedBox());
      expect(source.listening, isFalse);
      expect(source.cancels, 1);
    });

    testWidgets('the stream stops in the background and restarts on resume', (
      tester,
    ) async {
      final source = FakeMapLocationSource();
      await pumpMap(tester, source: source);
      expect(source.listening, isTrue);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(source.listening, isFalse);
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      await tester.pump();
      expect(source.listening, isTrue);
      expect(source.listens, 2);
      await emit(tester, source, 10.002, 20.002);
      expectNear(markerPoint(tester), const LatLng(10.002, 20.002));
    });

    testWidgets('the stream stops while another screen covers the map', (
      tester,
    ) async {
      final source = FakeMapLocationSource();
      await pumpMap(tester, source: source);
      await tester.tap(find.byKey(const ValueKey('action-Walk')));
      await tester.pumpAndSettle();
      expect(source.listening, isFalse);
      GoRouter.of(tester.element(find.text('page ${AppRoutes.walk}'))).pop();
      await tester.pumpAndSettle();
      expect(source.listening, isTrue);
      expect(source.listens, 2);
    });

    testWidgets('the stream stops while the Filters sheet is open', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final source = FakeMapLocationSource();
      await pumpMap(tester, source: source);
      expect(source.listening, isTrue);
      await tester.tap(find.byKey(const ValueKey('action-Filters')));
      await tester.pumpAndSettle();
      expect(source.listening, isFalse);
      await tester.tap(
        find.byKey(AeroSegmentedSwitch.segmentKey(MapLayerMode.dots)),
      );
      await tester.pump();
      expect(source.listening, isFalse);
      Navigator.of(tester.element(find.byType(FilterSheet))).pop();
      await tester.pumpAndSettle();
      expect(source.listening, isTrue);
      expect(source.listens, 2);
    });

    testWidgets('the stream restarts when a walk ends', (tester) async {
      final source = FakeMapLocationSource();
      final walk = FakeWalkController(
        const WalkState(status: WalkStatus.running),
      );
      await pumpMap(tester, source: source, walkController: walk);
      expect(source.listens, 1);
      walk.set(const WalkState());
      await tester.pump();
      await tester.pump();
      expect(source.cancels, 1);
      expect(source.listening, isTrue);
      expect(source.listens, 2);
    });

    testWidgets('a stream error stops the stream and shows NO GPS', (
      tester,
    ) async {
      final source = FakeMapLocationSource();
      await pumpMap(tester, source: source);
      expect(find.text('GPS LOCK'), findsOneWidget);
      source.fail(Exception('gps lost'));
      await tester.pump();
      await tester.pump();
      expect(source.listening, isFalse);
      expect(find.text('NO GPS'), findsOneWidget);
      expect(following(tester), isFalse);
    });

    group('filtered marker', () {
      const origin = LatLng(10, 20);
      const metersPerDegLat = earthRadiusM * math.pi / 180;
      final metersPerDegLng =
          metersPerDegLat * math.cos(origin.latitude * math.pi / 180);

      LatLng at(double east, double north) => LatLng(
        origin.latitude + north / metersPerDegLat,
        origin.longitude + east / metersPerDegLng,
      );

      double metersBetween(LatLng a, LatLng b) => haversineDistanceM(
        (lat: a.latitude, lng: a.longitude),
        (lat: b.latitude, lng: b.longitude),
      );

      /// Emits [point] 1 s after the previous fix with a Doppler speed.
      Future<void> emitAt(
        WidgetTester tester,
        FakeMapLocationSource source,
        LatLng point, {
        double accuracy = 5,
        double? speedMps,
      }) async {
        source.emit(
          point.latitude,
          point.longitude,
          after: const Duration(seconds: 1),
          accuracy: accuracy,
          speedMps: speedMps,
          speedAccuracyMps: speedMps == null ? null : 0.5,
        );
        await tester.pump();
        await tester.pump();
      }

      Iterable<CircleMarker> accuracyRings(WidgetTester tester) => tester
          .widgetList<CircleLayer>(find.byType(CircleLayer))
          .expand((layer) => layer.circles)
          .where((circle) => circle.key == MapScreen.accuracyRingKey);

      testWidgets('a one-fix 50 m spike does not move a still phone', (
        tester,
      ) async {
        final source = FakeMapLocationSource();
        await pumpMap(tester, source: source, motion: FakeMotionService(true));
        final rng = math.Random(3);
        for (var i = 0; i < 10; i++) {
          final jitter = at(rng.nextDouble() * 4 - 2, rng.nextDouble() * 4 - 2);
          await emitAt(tester, source, jitter, speedMps: 0);
        }
        final before = markerPoint(tester);
        await emitAt(tester, source, at(0, 50), speedMps: 0);
        expectNear(markerPoint(tester), before);
        await emitAt(tester, source, at(1, -1), speedMps: 0);
        expect(metersBetween(markerPoint(tester), before), lessThan(1));
      });

      testWidgets('a one-fix 50 m spike does not move a walking marker', (
        tester,
      ) async {
        final source = FakeMapLocationSource();
        await pumpMap(tester, source: source);
        for (var i = 1; i <= 15; i++) {
          await emitAt(tester, source, at(1.4 * i, 0), speedMps: 1.4);
        }
        final before = markerPoint(tester);
        await emitAt(tester, source, at(1.4 * 16, 50), speedMps: 1.4);
        expectNear(markerPoint(tester), before);
        await emitAt(tester, source, at(1.4 * 17, 0), speedMps: 1.4);
        expect(
          metersBetween(markerPoint(tester), at(1.4 * 17, 0)),
          lessThan(5),
        );
      });

      testWidgets('noisy fixes along a straight walk give a smooth path', (
        tester,
      ) async {
        final source = FakeMapLocationSource();
        await pumpMap(tester, source: source);
        // 1.4 m/s heading east-north-east from the located position; each
        // fix is displaced up to 10 m in a random direction and reports
        // 10 m accuracy.
        final rng = math.Random(42);
        const ve = 1.4, vn = 0.7;
        final speed = math.sqrt(ve * ve + vn * vn);
        // The first fixes start the smoother.
        const warmUp = 10;
        var worstFromLine = 0.0;
        var worstRawFromLine = 0.0;
        for (var i = 1; i <= 120; i++) {
          final angle = rng.nextDouble() * 2 * math.pi;
          final radius = 10 * rng.nextDouble();
          await emitAt(
            tester,
            source,
            at(
              ve * i + radius * math.cos(angle),
              vn * i + radius * math.sin(angle),
            ),
            accuracy: 10,
            speedMps: speed,
          );
          worstRawFromLine = math.max(
            worstRawFromLine,
            (radius * math.sin(angle - math.atan2(vn, ve))).abs(),
          );
          if (i <= warmUp) continue;
          final marker = markerPoint(tester);
          final east = (marker.longitude - origin.longitude) * metersPerDegLng;
          final north = (marker.latitude - origin.latitude) * metersPerDegLat;
          final fromLine = (east * vn - north * ve).abs() / speed;
          worstFromLine = math.max(worstFromLine, fromLine);
        }
        expect(worstRawFromLine, greaterThan(8));
        expect(worstFromLine, lessThan(5));
      });

      for (final doppler in [true, false]) {
        testWidgets('the marker follows a train at 30 m/s '
            '(${doppler ? 'with' : 'without'} Doppler speed)', (tester) async {
          final source = FakeMapLocationSource();
          await pumpMap(tester, source: source);
          for (var i = 1; i <= 20; i++) {
            await emitAt(
              tester,
              source,
              at(30.0 * i, 0),
              speedMps: doppler ? 30 : null,
            );
          }
          expect(metersBetween(markerPoint(tester), at(600, 0)), lessThan(30));
        });
      }

      testWidgets('shows a faint accuracy ring only above 20 m', (
        tester,
      ) async {
        final source = FakeMapLocationSource();
        await pumpMap(tester, source: source);
        expect(accuracyRings(tester), isEmpty);
        await emitAt(tester, source, at(1, 0), accuracy: 20);
        expect(accuracyRings(tester), isEmpty);
        await emitAt(tester, source, at(2, 0), accuracy: 35);
        final ring = accuracyRings(tester).single;
        expect(ring.radius, 35);
        expect(ring.useRadiusInMeter, isTrue);
        expect(ring.point, markerPoint(tester));
        expect(ring.color.a, lessThan(0.5));
        await emitAt(tester, source, at(3, 0), accuracy: 8);
        expect(accuracyRings(tester), isEmpty);
      });

      testWidgets('LOCATE centres on the raw fix and reseeds the filters', (
        tester,
      ) async {
        final source = FakeMapLocationSource();
        await pumpMap(tester, source: source);
        for (var i = 1; i <= 5; i++) {
          await emitAt(tester, source, at(1.4 * i, 0), speedMps: 1.4);
        }
        // 1 km away: the speed gate would reject it from the old fixes.
        source.oneShot = at(1000, 0);
        await tester.tap(find.byKey(MapScreen.centerKeyKey));
        await tester.pump();
        await tester.pump();
        expectNear(markerPoint(tester), at(1000, 0));
        expectNear(cameraCenter(tester), at(1000, 0));
        await emitAt(tester, source, at(1003, 0), speedMps: 1.4);
        final marker = markerPoint(tester);
        expect(metersBetween(marker, at(1003, 0)), lessThan(3));
        expect(metersBetween(marker, at(1000, 0)), lessThan(3));
        expectNear(cameraCenter(tester), marker);
      });
    });
  });
}
