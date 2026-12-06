import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/gel_button.dart';
import '../../../core/theme/widgets/glass_panel.dart';
import '../../sensing/data/location_service.dart';
import 'filter_sheet.dart';
import 'heatmap_layer.dart';
import 'map_providers.dart';
import 'spot_markers_layer.dart';

/// Base map with the user's location and the main action bar.
class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  static const _fallbackCenter = LatLng(48.8566, 2.3522);
  static const _fallbackZoom = 3.0;
  static const _locatedZoom = 16.0;

  final MapController _controller = MapController();

  @override
  void initState() {
    super.initState();
    // Silent attempt; failures only surface when the user taps the button.
    WidgetsBinding.instance.addPostFrameCallback((_) => _locate(silent: true));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _locate({bool silent = false}) async {
    final state = await ref.read(mapLocationProvider.notifier).locate();
    if (!mounted) return;
    final position = state.position;
    if (state.failure == null && position != null) {
      _controller.move(position, _locatedZoom);
    } else if (!silent) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_failureMessage(state.failure))));
    }
  }

  static String _failureMessage(LocationFailure? failure) => switch (failure) {
    LocationFailure.permissionDenied => 'Location permission is denied.',
    LocationFailure.serviceDisabled => 'Turn on location services.',
    _ => 'Could not get your location.',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Map')),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _controller,
            options: const MapOptions(
              initialCenter: _fallbackCenter,
              initialZoom: _fallbackZoom,
            ),
            children: _buildLayers(),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: GelButton(
                        onPressed: _locate,
                        padding: const EdgeInsets.all(12),
                        child: const Icon(
                          Icons.my_location,
                          semanticLabel: 'Center on me',
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Align(
                      alignment: Alignment.centerRight,
                      child: _Attribution(),
                    ),
                    const SizedBox(height: 8),
                    const _ActionBar(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Map layers, bottom to top. Add or swap one entry per feature.
  List<Widget> _buildLayers() => [
    _buildTileLayer(),
    const HeatmapLayer(),
    const SpotMarkersLayer(),
    _buildLocationLayer(),
  ];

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

class _Attribution extends StatelessWidget {
  const _Attribution();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        color: AsfColors.main,
        borderRadius: BorderRadius.all(Radius.circular(4)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(
          '\u00A9 OpenStreetMap contributors',
          style: TextStyle(color: AsfColors.text, fontSize: 11),
        ),
      ),
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar();

  static const _actions = <(String, String, IconData)>[
    ('Walk', AppRoutes.walk, Icons.directions_walk),
    ('Pin', AppRoutes.quickPin, Icons.push_pin),
    ('Scan', AppRoutes.scan, Icons.view_in_ar),
    ('Storage', AppRoutes.storage, Icons.storage),
    ('Settings', AppRoutes.settings, Icons.settings),
  ];

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.all(8),
      child: Row(
        children: [
          _ActionButton(
            label: 'Filters',
            icon: Icons.tune,
            onPressed: () => showFilterSheet(context),
          ),
          for (final (label, route, icon) in _actions) ...[
            const SizedBox(width: 6),
            _ActionButton(
              label: label,
              icon: icon,
              onPressed: () => context.push(route),
            ),
          ],
        ],
      ),
    );
  }
}

/// One equal-width pill; the label stays on a single line and scales down
/// instead of wrapping.
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GelButton(
        key: ValueKey('action-$label'),
        onPressed: onPressed,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20),
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: const TextStyle(fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
