import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/map/presentation/filter_providers.dart';
import 'package:mobile/features/map/presentation/spot_markers_layer.dart';
import 'package:mobile/features/spots/data/spot_providers.dart';
import 'package:mobile/features/spots/domain/spot.dart';
import 'package:mobile/features/spots/domain/spot_tag.dart';

Spot _spot(int id, SpotTag? tag, double? db) => Spot(
  id: id,
  title: 'Spot $id',
  tag: tag,
  latitude: 10,
  longitude: 20,
  dbAvg: db,
  createdAt: DateTime(2026, 1, 1, 8),
);

void main() {
  test('visibleSpotsProvider applies tag and dB filters', () async {
    final container = ProviderContainer(
      overrides: [
        spotsProvider.overrideWith(
          (ref) => Stream.value([
            _spot(1, SpotTag.cafe, 40),
            _spot(2, SpotTag.nature, 40),
            _spot(3, null, 40),
            _spot(4, SpotTag.cafe, 90),
          ]),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(visibleSpotsProvider, (_, _) {});
    await container.read(spotsProvider.future);

    List<int?> ids() => [
      for (final s in container.read(visibleSpotsProvider)) s.id,
    ];
    expect(ids(), [1, 2, 3, 4]);

    container.read(mapFilterProvider.notifier).toggleTag('Cafe');
    expect(ids(), [1, 4]);

    container.read(mapFilterProvider.notifier).setMaxDb(60);
    expect(ids(), [1]);
  });
}
