import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/permission_service.dart';
import 'location_service.dart';

/// Source of positions. Override in tests with a fake.
final locationSourceProvider = Provider<LocationSource>(
  (ref) => const GeolocatorLocationSource(),
);

final locationServiceProvider = Provider<LocationService>(
  (ref) => LocationService(
    source: ref.watch(locationSourceProvider),
    permissions: ref.watch(permissionServiceProvider),
  ),
);
