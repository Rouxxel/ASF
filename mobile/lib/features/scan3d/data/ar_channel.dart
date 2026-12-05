import 'dart:async';

import 'package:flutter/services.dart';

import '../domain/scan_models.dart';

/// Typed failure raised by [ArChannel] operations.
class ArFailure implements Exception {
  const ArFailure(this.code, [this.message]);

  /// Code from the platform side, or `unsupported` / `malformed`.
  final String code;
  final String? message;

  @override
  String toString() => 'ArFailure($code${message == null ? '' : ': $message'})';
}

/// Client for the native ARCore scanner.
///
/// Contract (implemented natively under the `asf/ar` channels):
/// - `isSupported()` returns `{arcore: bool, depth: bool}`.
/// - `startScan()` returns nothing. Pose events begin on [poseEvents].
/// - `stopScan()` returns `{glbPath: String, sizeBytes: int}`.
/// - [poseEvents] emits `{offsetMs, x, y, z, trackingState, pointCount}`.
abstract class ArChannel {
  /// Device capabilities. Never throws for a missing native side; returns
  /// [ArSupport.none] instead. Throws [ArFailure] on platform errors.
  Future<ArSupport> isSupported();

  /// Starts a scan. Throws [ArFailure].
  Future<void> startScan();

  /// Stops the scan and returns the written file. Throws [ArFailure].
  Future<ScanResult> stopScan();

  /// Pose samples while scanning. Emits nothing when the native side is missing.
  /// Platform errors arrive as [ArFailure] stream errors.
  Stream<ScanPoseEvent> poseEvents();
}

/// [ArChannel] backed by Flutter platform channels.
class PlatformArChannel implements ArChannel {
  PlatformArChannel({MethodChannel? method, EventChannel? events})
    : _method = method ?? const MethodChannel('asf/ar'),
      _events = events ?? const EventChannel('asf/ar/events');

  final MethodChannel _method;
  final EventChannel _events;

  @override
  Future<ArSupport> isSupported() async {
    try {
      final map = await _method.invokeMapMethod<Object?, Object?>(
        'isSupported',
      );
      return map == null ? ArSupport.none : ArSupport.fromMap(map);
    } on MissingPluginException {
      return ArSupport.none;
    } on PlatformException catch (e) {
      throw ArFailure(e.code, e.message);
    }
  }

  @override
  Future<void> startScan() async {
    try {
      await _method.invokeMethod<void>('startScan');
    } on MissingPluginException {
      throw const ArFailure('unsupported', 'AR is not available');
    } on PlatformException catch (e) {
      throw ArFailure(e.code, e.message);
    }
  }

  @override
  Future<ScanResult> stopScan() async {
    try {
      final map = await _method.invokeMapMethod<Object?, Object?>('stopScan');
      if (map == null) {
        throw const ArFailure('malformed', 'stopScan returned no result');
      }
      return ScanResult.fromMap(map);
    } on MissingPluginException {
      throw const ArFailure('unsupported', 'AR is not available');
    } on PlatformException catch (e) {
      throw ArFailure(e.code, e.message);
    } on FormatException catch (e) {
      throw ArFailure('malformed', e.message);
    }
  }

  @override
  Stream<ScanPoseEvent> poseEvents() {
    return _events.receiveBroadcastStream().transform(
      StreamTransformer<dynamic, ScanPoseEvent>.fromHandlers(
        handleData: (data, sink) {
          if (data is! Map) {
            sink.addError(const ArFailure('malformed', 'event is not a map'));
            return;
          }
          try {
            sink.add(ScanPoseEvent.fromMap(data.cast<Object?, Object?>()));
          } on FormatException catch (e) {
            sink.addError(ArFailure('malformed', e.message));
          }
        },
        handleError: (error, stack, sink) {
          if (error is MissingPluginException) {
            return; // Unsupported platform: behave as an empty stream.
          }
          if (error is PlatformException) {
            sink.addError(ArFailure(error.code, error.message), stack);
            return;
          }
          sink.addError(error, stack);
        },
      ),
    );
  }
}

/// In-memory [ArChannel] for tests of other features.
class FakeArChannel implements ArChannel {
  FakeArChannel({
    this.support = ArSupport.none,
    this.result = const ScanResult(glbPath: '/tmp/fake.glb', sizeBytes: 0),
    this.failure,
  });

  ArSupport support;
  ScanResult result;

  /// When set, every call throws this failure.
  ArFailure? failure;

  bool scanning = false;
  int startCalls = 0;
  int stopCalls = 0;

  final StreamController<ScanPoseEvent> _controller =
      StreamController<ScanPoseEvent>.broadcast();

  /// Pushes a pose event to listeners.
  void emit(ScanPoseEvent event) => _controller.add(event);

  Future<void> close() => _controller.close();

  @override
  Future<ArSupport> isSupported() async {
    final f = failure;
    if (f != null) throw f;
    return support;
  }

  @override
  Future<void> startScan() async {
    final f = failure;
    if (f != null) throw f;
    startCalls++;
    scanning = true;
  }

  @override
  Future<ScanResult> stopScan() async {
    final f = failure;
    if (f != null) throw f;
    stopCalls++;
    scanning = false;
    return result;
  }

  @override
  Stream<ScanPoseEvent> poseEvents() => _controller.stream;
}
