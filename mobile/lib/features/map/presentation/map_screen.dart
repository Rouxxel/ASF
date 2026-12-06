import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/aero_hardware_key.dart';
import '../../../core/theme/widgets/aero_orb_button.dart';
import '../../../core/theme/widgets/aero_segmented_switch.dart';
import '../../../core/theme/widgets/aero_top_bar.dart';
import '../../../core/theme/widgets/glass_panel.dart';
import '../../sensing/data/location_service.dart';
import '../../settings/data/settings_repository.dart';
import '../../walk/presentation/walk_controller.dart';
import 'filter_sheet.dart';
import 'heatmap_blob_layer.dart';
import 'heatmap_layer.dart';
import 'map_providers.dart';
import 'spot_markers_layer.dart';

/// Base map with the user's location, a floating hardware header, a layer
/// switcher below it and the glass orb dock (a row in portrait, a rail on the
/// right in landscape).
class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  /// Key of the center-on-me chrome key.
  static const Key centerKeyKey = ValueKey('map.centerOnMe');

  /// Key of the OpenStreetMap attribution pill.
  static const Key attributionKey = ValueKey('map.attribution');

  /// Key of the orb dock.
  static const Key dockKey = ValueKey('map.dock');

  /// Key of the map layer switcher.
  static const Key layerSwitchKey = ValueKey('map.layerSwitch');

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  static const _fallbackCenter = LatLng(48.8566, 2.3522);
  static const _fallbackZoom = 3.0;
  static const _locatedZoom = 16.0;
  static const _overlayPadding = EdgeInsets.all(12);
  static const _gap = 8.0;

  final MapController _controller = MapController();
  late final MapLocationNotifier _location;
  late final AppLifecycleListener _lifecycle;

  /// Whether the camera re-centres on each new fix. LOCATE turns it on, a
  /// user drag or pinch turns it off.
  bool _following = false;

  /// Set once the user has been located; the live stream then runs while
  /// the map is the visible route and the app is in the foreground.
  bool _liveWanted = false;
  bool _routeCurrent = true;
  bool _appVisible = true;

  @override
  void initState() {
    super.initState();
    _location = ref.read(mapLocationProvider.notifier);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _appVisible = lifecycle == null || _isVisible(lifecycle);
    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycleChanged);
    // Silent attempt; failures only surface when the user taps the button.
    WidgetsBinding.instance.addPostFrameCallback((_) => _locate(silent: true));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A covered map stops listening, so a walk started on the screen above
    // opens its own foreground position stream instead of sharing this one.
    final current = ModalRoute.isCurrentOf(context) ?? true;
    if (current != _routeCurrent) {
      _routeCurrent = current;
      _syncTracking();
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _location.stopTracking();
    _controller.dispose();
    super.dispose();
  }

  static bool _isVisible(AppLifecycleState state) =>
      state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;

  void _onLifecycleChanged(AppLifecycleState state) {
    final visible = _isVisible(state);
    if (visible == _appVisible) return;
    _appVisible = visible;
    _syncTracking();
  }

  /// Runs the live stream exactly while it is wanted and the map is seen.
  void _syncTracking() {
    if (_liveWanted && _routeCurrent && _appVisible) {
      unawaited(_location.startTracking());
    } else {
      _location.stopTracking();
    }
  }

  /// Re-opens the live stream, e.g. after a walk ends, so the map does not
  /// keep the walk's foreground stream (and its notification) alive.
  void _restartTracking() {
    _location.stopTracking();
    _syncTracking();
  }

  Future<void> _locate({bool silent = false}) async {
    final state = await _location.locate();
    if (!mounted) return;
    final position = state.position;
    if (state.failure == null && position != null) {
      _controller.move(position, _locatedZoom);
      setState(() => _following = true);
      _liveWanted = true;
      _syncTracking();
    } else if (!silent) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_failureMessage(state.failure))));
    }
  }

  void _onLocationChanged(MapLocationState? previous, MapLocationState next) {
    if (next.failure != null) {
      _liveWanted = false;
      if (_following) setState(() => _following = false);
      return;
    }
    final position = next.position;
    if (_following && position != null && position != previous?.position) {
      _controller.move(position, _controller.camera.zoom);
    }
  }

  void _onCameraChanged(MapCamera camera, bool hasGesture) {
    if (hasGesture && _following) setState(() => _following = false);
  }

  static String _failureMessage(LocationFailure? failure) => switch (failure) {
    LocationFailure.permissionDenied => 'Location permission is denied.',
    LocationFailure.serviceDisabled => 'Turn on location services.',
    _ => 'Could not get your location.',
  };

  @override
  Widget build(BuildContext context) {
    ref.listen(mapLocationProvider, _onLocationChanged);
    ref.listen(
      walkControllerProvider.select((state) => state.isActive),
      (_, _) => _restartTracking(),
    );
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const AeroTopBar(
        title: 'Map Radar',
        blurred: true,
        status: _MapStatusLed(),
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: FlutterMap(
              mapController: _controller,
              options: MapOptions(
                initialCenter: _fallbackCenter,
                initialZoom: _fallbackZoom,
                onPositionChanged: _onCameraChanged,
              ),
              children: _buildLayers(),
            ),
          ),
          // The overlay only hit-tests its controls, so map gestures pass
          // through the empty space.
          Positioned.fill(
            child: SafeArea(
              child: Padding(
                padding: _overlayPadding,
                child: landscape
                    ? _buildLandscapeControls()
                    : _buildPortraitControls(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Layer switcher at the top, then center key and attribution above a
  /// horizontal dock.
  Widget _buildPortraitControls() => Column(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      const Center(child: _LayerSwitch()),
      const Spacer(),
      _CenterKey(following: _following, onPressed: _locate),
      const SizedBox(height: _gap),
      const _Attribution(),
      const SizedBox(height: _gap),
      const Center(child: _Dock(direction: Axis.horizontal)),
    ],
  );

  /// Layer switcher at the top of the map area, center key and attribution
  /// in its bottom right corner, all left of a vertical rail.
  Widget _buildLandscapeControls() => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const Center(child: _LayerSwitch()),
            const Spacer(),
            _CenterKey(following: _following, onPressed: _locate),
            const SizedBox(height: _gap),
            const _Attribution(),
          ],
        ),
      ),
      const SizedBox(width: _gap),
      const _Dock(direction: Axis.vertical),
    ],
  );

  /// Map layers, bottom to top. Add or swap one entry per feature.
  List<Widget> _buildLayers() {
    final mode = ref.watch(mapLayerModeProvider).value ?? defaultMapLayerMode;
    final blobs = mode == MapLayerMode.both || mode == MapLayerMode.heatmap;
    final dots = mode == MapLayerMode.both || mode == MapLayerMode.dots;
    return [
      _buildTileLayer(),
      if (blobs) const HeatmapBlobLayer(),
      if (dots) const HeatmapLayer(),
      const SpotMarkersLayer(),
      _buildLocationLayer(),
    ];
  }

  Widget _buildTileLayer() => TileLayer(
    urlTemplate: osmTileUrlTemplate,
    userAgentPackageName: mapUserAgentPackageName,
    tileProvider: ref.watch(tileProviderProvider),
  );

  Widget _buildLocationLayer() {
    final position = ref.watch(mapLocationProvider).position;
    return MarkerLayer(
      markers: [
        if (position != null)
          Marker(
            point: position,
            width: 24,
            height: 24,
            child: const DecoratedBox(
              key: ValueKey('location-marker'),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AsfColors.extra,
                border: Border.fromBorderSide(
                  BorderSide(color: AsfColors.white, width: 3),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Header status LED: `MIC LIVE` while a walk records, `PAUSED` while it is
/// paused, otherwise `GPS LOCK` or a dim `NO GPS` from the map location.
class _MapStatusLed extends ConsumerWidget {
  const _MapStatusLed();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final walkStatus = ref.watch(
      walkControllerProvider.select((state) => state.status),
    );
    final location = ref.watch(mapLocationProvider);
    return switch (walkStatus) {
      WalkStatus.running => const AeroStatusLed(label: 'MIC LIVE'),
      WalkStatus.paused || WalkStatus.pausedLowBattery => const AeroStatusLed(
        label: 'PAUSED',
        color: AsfColors.amberPeak,
      ),
      _ when location.position != null && location.failure == null =>
        const AeroStatusLed(label: 'GPS LOCK'),
      _ => const AeroStatusLed(
        label: 'NO GPS',
        color: AsfColors.crimsonPulse,
        active: false,
      ),
    };
  }
}

/// Four-way switch choosing which reading layers the map draws; the choice
/// is persisted in settings.
class _LayerSwitch extends ConsumerWidget {
  const _LayerSwitch();

  static const double _maxWidth = 360;

  static const _segments = <(MapLayerMode, String, IconData?)>[
    (MapLayerMode.both, 'BOTH', Icons.layers),
    (MapLayerMode.heatmap, 'HEATMAP', Icons.blur_on),
    (MapLayerMode.dots, 'DOTS', Icons.scatter_plot),
    (MapLayerMode.off, 'OFF', Icons.layers_clear),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(mapLayerModeProvider).value ?? defaultMapLayerMode;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _maxWidth),
      child: AeroSegmentedSwitch<MapLayerMode>(
        key: MapScreen.layerSwitchKey,
        semanticsLabel: 'Map layers',
        segments: _segments,
        value: mode,
        onChanged: (value) =>
            ref.read(mapLayerModeProvider.notifier).setMode(value),
      ),
    );
  }
}

/// Small chrome key that centers the map on the user. Its LED is lit while
/// the camera follows the user.
class _CenterKey extends StatelessWidget {
  const _CenterKey({required this.following, required this.onPressed});

  final bool following;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Center on me',
      child: AeroHardwareKey(
        key: MapScreen.centerKeyKey,
        icon: Icons.my_location,
        label: 'LOCATE',
        active: following,
        onPressed: onPressed,
      ),
    );
  }
}

/// OpenStreetMap attribution in a smoked-glass pill.
class _Attribution extends StatelessWidget {
  const _Attribution();

  @override
  Widget build(BuildContext context) {
    return const GlassPanel(
      key: MapScreen.attributionKey,
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      borderRadius: BorderRadius.all(Radius.circular(999)),
      child: Text(
        '\u00A9 OpenStreetMap contributors',
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: AsfColors.textPrimary,
          fontSize: 11,
          shadows: AsfShadows.text,
        ),
      ),
    );
  }
}

/// The six map actions as equal-size glass orbs.
class _Dock extends StatelessWidget {
  const _Dock({required this.direction});

  final Axis direction;

  static const _routes = <(String, AeroOrbAction, String)>[
    ('Walk', AeroOrbAction.walk, AppRoutes.walk),
    ('Pin', AeroOrbAction.pin, AppRoutes.quickPin),
    ('Scan', AeroOrbAction.scan, AppRoutes.scan),
    ('Storage', AeroOrbAction.storage, AppRoutes.storage),
    ('Settings', AeroOrbAction.settings, AppRoutes.settings),
  ];

  @override
  Widget build(BuildContext context) {
    return AeroOrbDock(
      key: MapScreen.dockKey,
      direction: direction,
      children: [
        AeroOrbButton(
          key: const ValueKey('action-Filters'),
          action: AeroOrbAction.filters,
          label: 'Filters',
          onPressed: () => showFilterSheet(context),
        ),
        for (final (label, action, route) in _routes)
          AeroOrbButton(
            key: ValueKey('action-$label'),
            action: action,
            label: label,
            onPressed: () => context.push(route),
          ),
      ],
    );
  }
}
