// Final UI sweep: pumps every app route (plus the map filter sheet) on small
// portrait and landscape surfaces with large text and checks the layout, and
// scans `lib/` for widgets and colors that bypass the theme.

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/app.dart';
import 'package:mobile/core/router/app_router.dart';
import 'package:mobile/core/services/app_paths.dart';
import 'package:mobile/core/services/permission_service.dart';
import 'package:mobile/core/theme/motion.dart';
import 'package:mobile/features/map/data/readings_query.dart';
import 'package:mobile/features/map/presentation/filter_sheet.dart';
import 'package:mobile/features/map/presentation/map_providers.dart';
import 'package:mobile/features/map/presentation/map_screen.dart';
import 'package:mobile/features/scan3d/data/ar_channel.dart';
import 'package:mobile/features/scan3d/data/ar_providers.dart';
import 'package:mobile/features/scan3d/data/waypoint_repository.dart';
import 'package:mobile/features/scan3d/presentation/scan_controller.dart';
import 'package:mobile/features/scan3d/presentation/scan_screen.dart';
import 'package:mobile/features/sensing/data/audio_level_service.dart';
import 'package:mobile/features/sensing/data/audio_providers.dart';
import 'package:mobile/features/sensing/data/location_providers.dart';
import 'package:mobile/features/sensing/data/location_service.dart';
import 'package:mobile/features/sensing/data/visualizer_providers.dart';
import 'package:mobile/features/sensing/domain/rolling_db_window.dart';
import 'package:mobile/features/sensing/presentation/live_meter.dart';
import 'package:mobile/features/settings/data/settings_repository.dart';
import 'package:mobile/features/settings/presentation/permission_onboarding_screen.dart';
import 'package:mobile/features/settings/presentation/settings_screen.dart';
import 'package:mobile/features/spots/data/photo_service.dart';
import 'package:mobile/features/spots/data/spot_providers.dart';
import 'package:mobile/features/spots/data/spot_repository.dart';
import 'package:mobile/features/spots/domain/spot.dart';
import 'package:mobile/features/spots/domain/spot_tag.dart';
import 'package:mobile/features/spots/presentation/quick_pin_screen.dart';
import 'package:mobile/features/spots/presentation/spot_detail_screen.dart';
import 'package:mobile/features/storage/data/storage_usage.dart';
import 'package:mobile/features/storage/presentation/storage_screen.dart';
import 'package:mobile/features/viewer/data/viewer_model_provider.dart';
import 'package:mobile/features/viewer/presentation/viewer_screen.dart';
import 'package:mobile/features/walk/presentation/walk_controller.dart';
import 'package:mobile/features/walk/presentation/walk_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ---------------------------------------------------------------------------
// Fakes (same patterns as the per-screen tests).
// ---------------------------------------------------------------------------

const _stats = DbStats(leq: 62.4, min: 48, max: 103);
final _now = DateTime(2026, 1, 1, 12, 34, 56);

Spot _fakeSpot() => Spot(
  id: 1,
  title: 'Quiet corner by the library window',
  tag: SpotTag.study,
  notes: 'Near the window, busy at lunch time',
  latitude: 48.85,
  longitude: 2.35,
  dbAvg: 41.2,
  glbPath: 'scans/1.glb',
  glbSizeBytes: 2048,
  createdAt: DateTime(2025, 3, 4, 5, 6),
);

const _waypoints = [
  Waypoint(spotId: 1, x: 0, y: 0, z: 0, dbValue: 40, offsetMs: 0),
  Waypoint(spotId: 1, x: 1, y: 0, z: 0, dbValue: 90, offsetMs: 1),
];

class _FakeLocationSource implements LocationSource {
  @override
  Future<bool> isServiceEnabled() async => true;

  @override
  Future<LocationFix> currentPosition() async => LocationFix(
    latitude: 48.85,
    longitude: 2.35,
    accuracyMeters: 5,
    timestamp: DateTime(2026),
  );

  @override
  Stream<LocationFix> positions() => const Stream.empty();
}

class _FakeLocationService implements LocationService {
  @override
  Future<LocationResult> currentPosition() async => LocationResult.success(
    LocationFix(
      latitude: 48.85,
      longitude: 2.35,
      accuracyMeters: 5,
      timestamp: DateTime(2026),
    ),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePermissions implements PermissionService {
  @override
  Future<bool> isGranted(AppPermission permission) async => true;

  @override
  Future<bool> request(AppPermission permission) async => true;

  @override
  Future<bool> openSettings() async => true;
}

class _FakeAudio implements AudioLevelService {
  final controller = StreamController<DbStats>.broadcast();

  @override
  Stream<DbStats> get stats => controller.stream;

  @override
  bool get isRunning => true;

  @override
  Future<AudioStartResult> start() async => AudioStartResult.started;

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSpotRepository implements SpotRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePhotos implements PhotoService {
  @override
  Future<String?> capture() async => null;
}

class _FakeWalkController extends WalkController {
  @override
  WalkState build() => WalkState(
    status: WalkStatus.paused,
    sessionId: 1,
    startedAt: DateTime(2026, 1, 1, 12),
    pausedAt: _now,
    saved: 12345,
    rejected: 678,
  );
}

class _FakeScanController extends ScanController {
  @override
  ScanState build() => const ScanState(status: ScanStatus.ready);

  @override
  Future<void> checkSupport() async {}
}

class _FakeSpectrum extends SpectrumBandsNotifier {
  @override
  List<double> build() => List<double>.generate(24, (i) => i / 23);
}

class _FakeHistory extends LevelHistoryNotifier {
  @override
  List<double> build() => List<double>.filled(24, 0.25);
}

class _FixedThreshold extends StorageThresholdNotifier {
  @override
  Future<int> build() async => 1024 * 1024 * 1024;
}

List<Override> _overrides({required bool granted, required String root}) {
  final audio = _FakeAudio();
  addTearDown(audio.controller.close);
  return [
    aeroMotionEnabledProvider.overrideWithValue(false),
    requiredPermissionsGrantedProvider.overrideWith((ref) async => granted),
    permissionServiceProvider.overrideWithValue(_FakePermissions()),
    arChannelProvider.overrideWithValue(FakeArChannel()),
    appPathsProvider.overrideWith((ref) async => AppPaths(root)),
    // Map.
    readingsInBoundsProvider.overrideWith((ref, bounds) async => const []),
    spotsProvider.overrideWith((ref) => Stream.value([_fakeSpot()])),
    tileProviderProvider.overrideWithValue(BlankTileProvider()),
    locationSourceProvider.overrideWithValue(_FakeLocationSource()),
    // Walk.
    walkControllerProvider.overrideWith(_FakeWalkController.new),
    walkClockProvider.overrideWithValue(() => _now),
    liveDbStatsProvider.overrideWith((ref) => Stream.value(_stats)),
    visualizerUpdateIntervalProvider.overrideWithValue(Duration.zero),
    spectrumBandsProvider.overrideWith(_FakeSpectrum.new),
    levelHistoryProvider.overrideWith(_FakeHistory.new),
    // Quick pin.
    audioLevelServiceProvider.overrideWithValue(audio),
    locationServiceProvider.overrideWithValue(_FakeLocationService()),
    spotRepositoryProvider.overrideWith((ref) async => _FakeSpotRepository()),
    photoServiceProvider.overrideWith((ref) async => _FakePhotos()),
    // Spot detail and viewer.
    spotByIdProvider.overrideWith((ref, id) async => _fakeSpot()),
    spotWaypointsProvider.overrideWith((ref, id) async => _waypoints),
    viewerCacheDirProvider.overrideWith(
      (ref) async => Directory('$root/cache'),
    ),
    viewerDisplayPathProvider.overrideWith(
      (ref, key) async => key.originalPath,
    ),
    glbViewerBuilderProvider.overrideWithValue(
      (context, path) => const Text('fake viewer'),
    ),
    // Scan.
    scanControllerProvider.overrideWith(_FakeScanController.new),
    // Storage.
    storageUsageProvider.overrideWith(
      (ref) async => const StorageUsage(
        [
          SpotStorageUsage(
            spotId: 1,
            title: 'Quiet corner by the library window',
            glbBytes: 2048,
            photoBytes: 512,
          ),
        ],
        walkDataBytes: 4096,
        walkCount: 3,
        readingCount: 120,
        tileCacheBytes: 8192,
      ),
    ),
    storageThresholdBytesProvider.overrideWith(_FixedThreshold.new),
  ];
}

// ---------------------------------------------------------------------------
// Harness.
// ---------------------------------------------------------------------------

/// A route to sweep: its path, the screen type it shows, text that proves the
/// fakes were rendered (not a loading or error state), and whether the app
/// should see the permissions as granted.
typedef _Route = ({String path, Type screen, String marker, bool granted});

const List<_Route> _routes = [
  (path: AppRoutes.map, screen: MapScreen, marker: 'MAP RADAR', granted: true),
  (
    path: AppRoutes.walk,
    screen: WalkScreen,
    marker: 'WALK RECEIVER',
    granted: true,
  ),
  (
    path: AppRoutes.quickPin,
    screen: QuickPinScreen,
    marker: 'QUICK PIN',
    granted: true,
  ),
  (
    path: '/spot/1',
    screen: SpotDetailScreen,
    marker: 'busy at lunch time',
    granted: true,
  ),
  (
    path: AppRoutes.scan,
    screen: ScanScreen,
    marker: 'SPOT SCANNER',
    granted: true,
  ),
  (
    path: '/viewer/1',
    screen: ViewerScreen,
    marker: 'fake viewer',
    granted: true,
  ),
  (
    path: AppRoutes.storage,
    screen: StorageScreen,
    marker: 'WITHIN LIMIT',
    granted: true,
  ),
  (
    path: AppRoutes.settings,
    screen: SettingsScreen,
    marker: 'Microphone calibration',
    granted: true,
  ),
  (
    path: AppRoutes.onboarding,
    screen: PermissionOnboardingScreen,
    marker: 'No audio is recorded or stored',
    granted: false,
  ),
];

const List<Size> _sizes = [Size(320, 640), Size(640, 320)];

String _sizeLabel(Size size) => '${size.width.toInt()}x${size.height.toInt()}';

/// Pumps [AsfApp] with fakes on a [size] surface with 1.3x text, and pushes
/// [path] on top of the map (as the app does) unless it is the start route.
Future<void> _pumpRoute(
  WidgetTester tester,
  Directory root,
  Size size,
  _Route route,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);

  final container = ProviderContainer(
    overrides: _overrides(granted: route.granted, root: root.path),
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const AsfApp()),
  );
  await tester.pumpAndSettle();

  if (route.path != AppRoutes.map && route.path != AppRoutes.onboarding) {
    unawaited(container.read(appRouterProvider).push(route.path));
    await tester.pumpAndSettle();
  }
  // Let fake streams and futures deliver their values.
  await tester.pump();
  await tester.pumpAndSettle();
}

/// Scrolls every onstage scrollable to its end so content below the fold is
/// laid out and checked too.
Future<void> _scrollEverythingToEnd(WidgetTester tester) async {
  final states = tester
      .stateList<ScrollableState>(find.byType(Scrollable))
      .toList();
  for (final state in states) {
    if (!state.mounted) continue;
    final position = state.position;
    if (position.hasContentDimensions &&
        position.maxScrollExtent > position.pixels) {
      position.jumpTo(position.maxScrollExtent);
      await tester.pump();
    }
  }
  await tester.pumpAndSettle();
}

void _expectCleanLayout(WidgetTester tester, String what) {
  expect(tester.takeException(), isNull, reason: '$what threw or overflowed');
  expect(find.byType(AppBar), findsNothing, reason: '$what uses an AppBar');
}

// ---------------------------------------------------------------------------
// Static source checks.
// ---------------------------------------------------------------------------

/// Paths (relative to `mobile/`, with `/` separators) of every Dart file in
/// `lib/`.
List<String> _libFiles() {
  final files =
      Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .map((f) => f.path.replaceAll(r'\', '/'))
          .toList()
        ..sort();
  return files;
}

/// Files allowed to define raw colors: the theme, the heatmap dB scale and
/// the map palette presets (domain color definitions like the dB scale).
bool _mayDefineColors(String path) =>
    path.startsWith('lib/core/theme/') ||
    path == 'lib/features/map/domain/db_color_scale.dart' ||
    path == 'lib/features/map/domain/map_palette.dart';

/// Returns `path:line: text` for every line in [files] matching [pattern].
List<String> _hits(Iterable<String> files, RegExp pattern) => [
  for (final path in files)
    for (final (i, line) in File(path).readAsLinesSync().indexed)
      if (pattern.hasMatch(line)) '$path:${i + 1}: ${line.trim()}',
];

void main() {
  late Directory root;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    root = Directory.systemTemp.createTempSync('ui_sweep_test');
    // The viewer only shows the model frame when the scan file exists.
    File('${root.path}/scans/1.glb')
      ..createSync(recursive: true)
      ..writeAsBytesSync(const [0x67, 0x6c, 0x54, 0x46]);
  });

  tearDown(() => root.deleteSync(recursive: true));

  group('every route', () {
    for (final route in _routes) {
      for (final size in _sizes) {
        testWidgets('${route.path} at ${_sizeLabel(size)} with 1.3x text', (
          tester,
        ) async {
          await _pumpRoute(tester, root, size, route);
          expect(find.byType(route.screen), findsOneWidget);
          expect(find.textContaining(route.marker), findsWidgets);
          _expectCleanLayout(tester, route.path);
          await _scrollEverythingToEnd(tester);
          _expectCleanLayout(tester, '${route.path} scrolled to the end');
        });
      }
    }
  });

  group('filter sheet', () {
    for (final size in _sizes) {
      testWidgets('opens from the map at ${_sizeLabel(size)} with 1.3x text', (
        tester,
      ) async {
        await _pumpRoute(tester, root, size, _routes.first);
        await tester.tap(find.byKey(const ValueKey('action-Filters')));
        await tester.pumpAndSettle();
        expect(find.byType(FilterSheet), findsOneWidget);
        _expectCleanLayout(tester, 'filter sheet');
        await _scrollEverythingToEnd(tester);
        _expectCleanLayout(tester, 'filter sheet scrolled to the end');
      });
    }
  });

  group('source checks', () {
    final files = _libFiles();

    test('finds the app sources', () {
      expect(files, contains('lib/app.dart'));
      expect(files.length, greaterThan(20));
    });

    test('no AppBar is built anywhere in lib/', () {
      expect(_hits(files, RegExp(r'\bAppBar\(')), isEmpty);
    });

    test('raw Color(0x...) values only appear in the theme and dB scale', () {
      final outside = files.where((f) => !_mayDefineColors(f));
      expect(_hits(outside, RegExp(r'\bColor\(0x')), isEmpty);
    });

    test('Material Colors.* only appear in the theme and dB scale', () {
      final outside = files.where((f) => !_mayDefineColors(f));
      // Lookbehind keeps theme tokens such as `AsfColors.` out of the match.
      expect(_hits(outside, RegExp(r'(?<![A-Za-z0-9_])Colors\.')), isEmpty);
    });
  });
}
