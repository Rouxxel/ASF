import 'dart:math' as math;

/// A latitude/longitude pair in degrees.
typedef LatLngPoint = ({double lat, double lng});

const double earthRadiusM = 6371000.0;

/// Great-circle distance between [a] and [b] in meters (haversine).
double haversineDistanceM(LatLngPoint a, LatLngPoint b) {
  final lat1 = _rad(a.lat);
  final lat2 = _rad(b.lat);
  final dLat = lat2 - lat1;
  final dLng = _rad(b.lng - a.lng);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(dLng / 2), 2);
  final clamped = h.clamp(0.0, 1.0).toDouble();
  return 2 * earthRadiusM * math.asin(math.sqrt(clamped));
}

/// Total length in meters of the path through [points]; 0 for fewer than 2.
double pathDistanceM(List<LatLngPoint> points) {
  var total = 0.0;
  for (var i = 1; i < points.length; i++) {
    total += haversineDistanceM(points[i - 1], points[i]);
  }
  return total;
}

double _rad(double deg) => deg * math.pi / 180.0;
