import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/features/map/domain/db_color_scale.dart';
import 'package:mobile/features/map/presentation/spot_markers_layer.dart';
import 'package:mobile/features/spots/data/spot_providers.dart';
import 'package:mobile/features/spots/domain/spot.dart';

Spot _spot(int id, double db) => Spot(
  id: id,
  title: 'Spot $id',
  latitude: 10.0 + id,
  longitude: 20,
  dbAvg: db,
  createdAt: DateTime(2026),
);

Future<void> _pump(WidgetTester tester) async {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => FlutterMap(
          options: const MapOptions(
            initialCenter: LatLng(11, 20),
            initialZoom: 5,
          ),
          children: const [SpotMarkersLayer()],
        ),
      ),
      GoRoute(
        path: '/spot/:id',
        builder: (_, state) =>
            Scaffold(body: Text('detail ${state.pathParameters['id']}')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        spotsProvider.overrideWith(
          (ref) => Stream.value([_spot(1, 30), _spot(2, 85)]),
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('builds one marker per spot', (tester) async {
    await _pump(tester);
    final layer = tester.widget<MarkerLayer>(find.byType(MarkerLayer));
    expect(layer.markers, hasLength(2));
    expect(find.byKey(const ValueKey('spot-marker-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('spot-marker-2')), findsOneWidget);
  });

  testWidgets('colors markers by dB band', (tester) async {
    await _pump(tester);
    Color colorOf(int id) {
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byKey(ValueKey('spot-marker-$id')),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      return (box.decoration as BoxDecoration).color!;
    }

    expect(colorOf(1), DbBandColors.green);
    expect(colorOf(2), DbBandColors.red);
  });

  testWidgets('tapping a marker opens the spot detail route', (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('spot-marker-2')));
    await tester.pumpAndSettle();
    expect(find.text('detail 2'), findsOneWidget);
  });
}
