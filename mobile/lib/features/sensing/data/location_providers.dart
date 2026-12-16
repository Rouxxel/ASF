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

/// Source for positions that are only shown on screen, such as the live map
/// marker: the device positions of [locationSourceProvider] without the
/// foreground-service notification, which belongs to walks. A fake
/// overridden in [locationSourceProvider] is used as it is.
final screenLocationSourceProvider = Provider<LocationSource>((ref) {
  final source = ref.watch(locationSourceProvider);
  return source is GeolocatorLocationSource
      ? GeolocatorLocationSource(
          distanceFilterMeters: source.distanceFilterMeters,
          foregroundNotification: false,
        )
      : source;
});

/// [LocationService] over [screenLocationSourceProvider].
final screenLocationServiceProvider = Provider<LocationService>(
  (ref) => LocationService(
    source: ref.watch(screenLocationSourceProvider),
    permissions: ref.watch(permissionServiceProvider),
  ),
);

/// Source for a walk's position stream while the live walk notification is
/// shown: the native notification service already keeps the app in the
/// foreground (location and microphone types), so the device positions of
/// [locationSourceProvider] are read without the geolocator notification.
/// When the walk notification could not start, walks use
/// [locationServiceProvider] with its notification instead. A fake
/// overridden in [locationSourceProvider] is used as it is.
final walkNotificationLocationSourceProvider = Provider<LocationSource>((ref) {
  final source = ref.watch(locationSourceProvider);
  return source is GeolocatorLocationSource
      ? GeolocatorLocationSource(
          distanceFilterMeters: source.distanceFilterMeters,
          foregroundNotification: false,
        )
      : source;
});

/// [LocationService] over [walkNotificationLocationSourceProvider].
final walkNotificationLocationServiceProvider = Provider<LocationService>(
  (ref) => LocationService(
    source: ref.watch(walkNotificationLocationSourceProvider),
    permissions: ref.watch(permissionServiceProvider),
  ),
);
