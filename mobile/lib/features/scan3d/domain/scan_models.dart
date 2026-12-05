/// Which AR capabilities the device offers.
///
/// Wire shape of `isSupported()`: `{"arcore": bool, "depth": bool}`.
class ArSupport {
  const ArSupport({required this.arcore, required this.depth});

  /// No AR capability (non-Android, or ARCore missing).
  static const none = ArSupport(arcore: false, depth: false);

  final bool arcore;
  final bool depth;

  /// Parses the `isSupported()` payload. Missing or non-bool keys are false.
  factory ArSupport.fromMap(Map<Object?, Object?> map) {
    return ArSupport(
      arcore: map['arcore'] == true,
      depth: map['depth'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ArSupport && other.arcore == arcore && other.depth == depth;

  @override
  int get hashCode => Object.hash(arcore, depth);

  @override
  String toString() => 'ArSupport(arcore: $arcore, depth: $depth)';
}

/// One camera pose sample streamed while scanning.
///
/// Wire shape (every 500 ms):
/// `{"offsetMs": int, "x": double, "y": double, "z": double,
///   "trackingState": String, "pointCount": int}`.
/// `offsetMs` is milliseconds since `startScan()`. `x/y/z` are metres in the
/// ARCore session frame. `trackingState` is `TRACKING`, `PAUSED` or `STOPPED`.
/// `pointCount` is the accumulated point count so far.
class ScanPoseEvent {
  const ScanPoseEvent({
    required this.offsetMs,
    required this.x,
    required this.y,
    required this.z,
    required this.trackingState,
    required this.pointCount,
  });

  final int offsetMs;
  final double x;
  final double y;
  final double z;
  final String trackingState;
  final int pointCount;

  /// Parses an event payload. Throws [FormatException] if it is malformed.
  factory ScanPoseEvent.fromMap(Map<Object?, Object?> map) {
    final offsetMs = map['offsetMs'];
    final x = map['x'];
    final y = map['y'];
    final z = map['z'];
    final state = map['trackingState'];
    final count = map['pointCount'];
    if (offsetMs is! num ||
        x is! num ||
        y is! num ||
        z is! num ||
        state is! String ||
        count is! num) {
      throw FormatException('Malformed scan pose event: $map');
    }
    return ScanPoseEvent(
      offsetMs: offsetMs.toInt(),
      x: x.toDouble(),
      y: y.toDouble(),
      z: z.toDouble(),
      trackingState: state,
      pointCount: count.toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ScanPoseEvent &&
      other.offsetMs == offsetMs &&
      other.x == x &&
      other.y == y &&
      other.z == z &&
      other.trackingState == trackingState &&
      other.pointCount == pointCount;

  @override
  int get hashCode => Object.hash(offsetMs, x, y, z, trackingState, pointCount);

  @override
  String toString() =>
      'ScanPoseEvent($offsetMs ms, $x, $y, $z, $trackingState, $pointCount)';
}

/// Result of `stopScan()`.
///
/// Wire shape: `{"glbPath": String, "sizeBytes": int}`. `glbPath` is an
/// absolute path to the written `.glb` file.
class ScanResult {
  const ScanResult({required this.glbPath, required this.sizeBytes});

  final String glbPath;
  final int sizeBytes;

  /// Parses the `stopScan()` payload. Throws [FormatException] if malformed.
  factory ScanResult.fromMap(Map<Object?, Object?> map) {
    final path = map['glbPath'];
    final size = map['sizeBytes'];
    if (path is! String || size is! num) {
      throw FormatException('Malformed scan result: $map');
    }
    return ScanResult(glbPath: path, sizeBytes: size.toInt());
  }

  @override
  bool operator ==(Object other) =>
      other is ScanResult &&
      other.glbPath == glbPath &&
      other.sizeBytes == sizeBytes;

  @override
  int get hashCode => Object.hash(glbPath, sizeBytes);

  @override
  String toString() => 'ScanResult($glbPath, $sizeBytes bytes)';
}
