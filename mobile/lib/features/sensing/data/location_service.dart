import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../../../core/services/permission_service.dart';

/// A position fix with its reported horizontal accuracy.
class LocationFix {
  const LocationFix({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.timestamp,
    this.speedMps,
    this.speedAccuracyMps,
  });

  final double latitude;
  final double longitude;

  /// Estimated horizontal accuracy radius in meters.
  final double accuracyMeters;
  final DateTime timestamp;

  /// Ground speed in m/s measured by the receiver (Doppler), or null when the
  /// device does not report one.
  final double? speedMps;

  /// Estimated accuracy of [speedMps] in m/s, or null when not reported.
  final double? speedAccuracyMps;

  /// [speedMps] when it comes with a reported accuracy, otherwise null.
  /// Speeds without an accuracy are often placeholders (0 on Android).
  double? get dopplerSpeedMps =>
      speedMps != null && speedAccuracyMps != null ? speedMps : null;
}

/// Source of position data. Implemented by `geolocator` on device and by
/// fakes in tests.
abstract class LocationSource {
  /// Whether the device location service (GPS toggle) is switched on.
  Future<bool> isServiceEnabled();

  /// Reads a single current position.
  Future<LocationFix> currentPosition();

  /// Continuous position updates until the subscription is cancelled.
  Stream<LocationFix> positions();
}

/// Text shown in the Android foreground notification while tracking.
/// Deliberately generic so it reveals nothing on a lock screen.
const String locationNotificationTitle = 'Logging sound levels';
const String locationNotificationText = 'Logging sound levels';

/// [LocationSource] backed by the `geolocator` package.
class GeolocatorLocationSource implements LocationSource {
  const GeolocatorLocationSource({
    this.distanceFilterMeters = 0,
    this.foregroundNotification = true,
  });

  /// Minimum movement in meters before a new position is emitted.
  final int distanceFilterMeters;

  /// Whether [positions] runs as an Android foreground service with the
  /// [locationNotificationTitle] notification, so walks keep logging with
  /// the screen off. Screens that only show positions while visible turn it
  /// off.
  ///
  /// geolocator keeps one native position stream per app: while a stream is
  /// listened to, later callers share it with the settings it was opened
  /// with.
  final bool foregroundNotification;

  static LocationFix _fix(Position p) => LocationFix(
    latitude: p.latitude,
    longitude: p.longitude,
    accuracyMeters: p.accuracy,
    timestamp: p.timestamp,
    speedMps: p.speed.isFinite && p.speed >= 0 ? p.speed : null,
    speedAccuracyMps: p.speedAccuracy.isFinite && p.speedAccuracy > 0
        ? p.speedAccuracy
        : null,
  );

  @override
  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();

  @override
  Future<LocationFix> currentPosition() async => _fix(
    await Geolocator.getCurrentPosition(
      locationSettings: AndroidSettings(accuracy: LocationAccuracy.high),
    ),
  );

  @override
  Stream<LocationFix> positions() => Geolocator.getPositionStream(
    locationSettings: AndroidSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: distanceFilterMeters,
      foregroundNotificationConfig: foregroundNotification
          ? const ForegroundNotificationConfig(
              notificationTitle: locationNotificationTitle,
              notificationText: locationNotificationText,
              enableWakeLock: true,
              setOngoing: true,
            )
          : null,
    ),
  ).map(_fix);
}

/// Why a location request did not produce a position.
enum LocationFailure { permissionDenied, serviceDisabled, unavailable }

/// Maps an error emitted by a position stream to a [LocationFailure].
LocationFailure locationFailureOf(Object error) => switch (error) {
  PermissionDeniedException() => LocationFailure.permissionDenied,
  LocationServiceDisabledException() => LocationFailure.serviceDisabled,
  _ => LocationFailure.unavailable,
};

/// Outcome of [LocationService.currentPosition]: a fix or a failure.
class LocationResult {
  const LocationResult.success(LocationFix this.fix) : failure = null;
  const LocationResult.failure(LocationFailure this.failure) : fix = null;

  final LocationFix? fix;
  final LocationFailure? failure;

  bool get isSuccess => fix != null;
}

/// Outcome of [LocationService.positions].
class LocationStreamResult {
  const LocationStreamResult.success(Stream<LocationFix> this.stream)
    : failure = null;
  const LocationStreamResult.failure(LocationFailure this.failure)
    : stream = null;

  final Stream<LocationFix>? stream;
  final LocationFailure? failure;

  bool get isSuccess => stream != null;
}

/// Checks permission and device settings, then reads positions from a
/// [LocationSource]. Disabled location is returned as a typed result.
class LocationService {
  LocationService({required this.source, required this.permissions});

  final LocationSource source;
  final PermissionService permissions;

  /// Whether the device location service is switched on.
  Future<bool> isServiceEnabled() async {
    try {
      return await source.isServiceEnabled();
    } catch (_) {
      return false;
    }
  }

  Future<LocationFailure?> _precheck() async {
    var granted = await permissions.isGranted(AppPermission.location);
    if (!granted) granted = await permissions.request(AppPermission.location);
    if (!granted) return LocationFailure.permissionDenied;
    if (!await isServiceEnabled()) return LocationFailure.serviceDisabled;
    return null;
  }

  /// One-shot position.
  Future<LocationResult> currentPosition() async {
    try {
      final failure = await _precheck();
      if (failure != null) return LocationResult.failure(failure);
      return LocationResult.success(await source.currentPosition());
    } catch (_) {
      return const LocationResult.failure(LocationFailure.unavailable);
    }
  }

  /// Position updates, or the reason they cannot be started.
  Future<LocationStreamResult> positions() async {
    try {
      final failure = await _precheck();
      if (failure != null) return LocationStreamResult.failure(failure);
      return LocationStreamResult.success(source.positions());
    } catch (_) {
      return const LocationStreamResult.failure(LocationFailure.unavailable);
    }
  }
}
