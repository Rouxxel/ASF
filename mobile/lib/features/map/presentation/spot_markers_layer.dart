import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/tokens.dart';
import '../../spots/data/spot_providers.dart';
import '../../spots/domain/spot.dart';
import '../domain/db_color_scale.dart';
import 'filter_providers.dart';

/// Spots shown on the map. Apply the map filter here so every consumer
/// sees the same set.
final visibleSpotsProvider = Provider<List<Spot>>((ref) {
  final spots = ref.watch(spotsProvider).value ?? const <Spot>[];
  final filter = ref.watch(mapFilterProvider);
  if (filter.isEmpty) return spots;
  // A spot without a measured level is not excluded by the dB limit.
  return [
    for (final spot in spots)
      if (filter.matches(spot.dbAvg ?? 0, spot.createdAt, spot.tag?.label))
        spot,
  ];
});

/// One tappable marker per visible spot, colored by its average dB band.
class SpotMarkersLayer extends ConsumerWidget {
  const SpotMarkersLayer({super.key});

  static const double _size = 28;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spots = ref.watch(visibleSpotsProvider);
    return MarkerLayer(
      markers: [
        for (final spot in spots)
          if (spot.id != null)
            Marker(
              point: LatLng(spot.latitude, spot.longitude),
              width: _size,
              height: _size,
              child: _SpotMarker(spot: spot, id: spot.id!),
            ),
      ],
    );
  }
}

class _SpotMarker extends StatelessWidget {
  const _SpotMarker({required this.spot, required this.id});

  final Spot spot;
  final int id;

  @override
  Widget build(BuildContext context) {
    final db = spot.dbAvg;
    return GestureDetector(
      key: ValueKey('spot-marker-$id'),
      behavior: HitTestBehavior.opaque,
      onTap: () => context.push(AppRoutes.spot('$id')),
      child: Semantics(
        label: spot.title,
        button: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: db == null ? AsfColors.text : DbColorScale.colorFor(db),
            border: const Border.fromBorderSide(
              BorderSide(color: AsfColors.white, width: 2),
            ),
          ),
          child: const Icon(Icons.place, size: 16, color: AsfColors.main),
        ),
      ),
    );
  }
}
