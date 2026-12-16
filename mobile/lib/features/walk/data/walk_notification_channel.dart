import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Walk state shown by the live walk notification.
enum WalkNotificationStatus {
  running,
  paused,
  pausedVehicle,
  pausedLowBattery;

  /// Value sent over the channel (`status` in the snapshot map).
  String get wireName => name;
}

/// Action sent back by the notification keys or a tap on its body.
enum WalkNotificationEvent {
  pause,
  resume,
  stop,
  open;

  /// Maps a channel event string to an event, or null when unknown.
  static WalkNotificationEvent? tryParse(Object? value) {
    for (final event in values) {
      if (event.name == value) return event;
    }
    return null;
  }
}

/// Immutable telemetry pushed to the notification.
@immutable
class WalkNotificationSnapshot {
  const WalkNotificationSnapshot({
    required this.status,
    required this.elapsed,
    this.leqDb,
    this.nowDb,
    this.saved = 0,
    this.rejected = 0,
  });

  final WalkNotificationStatus status;

  /// Active walk time (frozen while paused).
  final Duration elapsed;

  /// Rolling LEQ; null or non-finite is shown as `--`.
  final double? leqDb;

  /// Instant level; null or non-finite is shown as `--`.
  final double? nowDb;

  /// Readings saved so far.
  final int saved;

  /// Fixes rejected so far.
  final int rejected;

  /// Channel map: `{status, elapsedMs, leqDb, nowDb, saved, rejected}`.
  /// Non-finite dB values are sent as null.
  Map<String, Object?> toMap() => {
    'status': status.wireName,
    'elapsedMs': elapsed.inMilliseconds,
    'leqDb': _finiteOrNull(leqDb),
    'nowDb': _finiteOrNull(nowDb),
    'saved': saved,
    'rejected': rejected,
  };

  static double? _finiteOrNull(double? value) =>
      value != null && value.isFinite ? value : null;

  @override
  bool operator ==(Object other) =>
      other is WalkNotificationSnapshot &&
      other.status == status &&
      other.elapsed == elapsed &&
      _sameDb(other.leqDb, leqDb) &&
      _sameDb(other.nowDb, nowDb) &&
      other.saved == saved &&
      other.rejected == rejected;

  // NaN != NaN, so compare the values that would be shown instead.
  static bool _sameDb(double? a, double? b) =>
      _finiteOrNull(a) == _finiteOrNull(b);

  @override
  int get hashCode => Object.hash(
    status,
    elapsed,
    _finiteOrNull(leqDb),
    _finiteOrNull(nowDb),
    saved,
    rejected,
  );

  @override
  String toString() => 'WalkNotificationSnapshot(${toMap()})';
}

/// Client for the native live walk notification.
///
/// Contract (implemented natively under the `asf/walk_notification`
/// channels, see ARCHITECTURE.md section 7.5):
/// - `start(snapshot) -> bool` starts the foreground service.
/// - `update(snapshot)` replaces the shown values; ignored when not started.
/// - `stop()` removes the notification; safe to call twice.
/// - [events] emits the notification keys and body taps.
abstract class WalkNotificationChannel {
  /// Shows the notification. Returns false when it could not start
  /// (unsupported platform or platform error); never throws.
  Future<bool> start(WalkNotificationSnapshot snapshot);

  /// Replaces the shown values. Never throws.
  Future<void> update(WalkNotificationSnapshot snapshot);

  /// Removes the notification. Never throws.
  Future<void> stop();

  /// Actions from the notification. Unknown values are dropped; emits
  /// nothing when the native side is missing.
  Stream<WalkNotificationEvent> get events;
}

/// [WalkNotificationChannel] backed by Flutter platform channels.
class MethodWalkNotificationChannel implements WalkNotificationChannel {
  MethodWalkNotificationChannel({MethodChannel? method, EventChannel? events})
    : _method = method ?? const MethodChannel('asf/walk_notification'),
      _events = events ?? const EventChannel('asf/walk_notification/actions');

  final MethodChannel _method;
  final EventChannel _events;

  @override
  Future<bool> start(WalkNotificationSnapshot snapshot) async {
    try {
      final started = await _method.invokeMethod<bool>(
        'start',
        snapshot.toMap(),
      );
      return started ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (e) {
      debugPrint('Walk notification start failed: ${e.code} ${e.message}');
      return false;
    }
  }

  @override
  Future<void> update(WalkNotificationSnapshot snapshot) =>
      _invokeQuietly('update', snapshot.toMap());

  @override
  Future<void> stop() => _invokeQuietly('stop');

  Future<void> _invokeQuietly(String method, [Object? arguments]) async {
    try {
      await _method.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // Unsupported platform: nothing is shown, nothing to do.
    } on PlatformException catch (e) {
      debugPrint('Walk notification $method failed: ${e.code} ${e.message}');
    }
  }

  @override
  Stream<WalkNotificationEvent> get events =>
      _events.receiveBroadcastStream().transform(
        StreamTransformer<dynamic, WalkNotificationEvent>.fromHandlers(
          handleData: (data, sink) {
            final event = WalkNotificationEvent.tryParse(data);
            if (event != null) sink.add(event);
          },
          handleError: (error, stack, sink) {
            if (error is MissingPluginException) {
              return; // Unsupported platform: behave as an empty stream.
            }
            sink.addError(error, stack);
          },
        ),
      );
}

/// In-memory [WalkNotificationChannel] for tests of other features.
class FakeWalkNotificationChannel implements WalkNotificationChannel {
  FakeWalkNotificationChannel({this.startResult = true});

  /// Value returned by [start].
  bool startResult;

  /// Snapshots passed to [start], in order.
  final List<WalkNotificationSnapshot> started = [];

  /// Snapshots passed to [update], in order.
  final List<WalkNotificationSnapshot> updates = [];

  int stopCalls = 0;

  /// True between a successful [start] and [stop].
  bool showing = false;

  final StreamController<WalkNotificationEvent> _controller =
      StreamController<WalkNotificationEvent>.broadcast();

  /// Pushes an action to listeners of [events].
  void emit(WalkNotificationEvent event) => _controller.add(event);

  Future<void> close() => _controller.close();

  @override
  Future<bool> start(WalkNotificationSnapshot snapshot) async {
    started.add(snapshot);
    showing = startResult;
    return startResult;
  }

  @override
  Future<void> update(WalkNotificationSnapshot snapshot) async {
    updates.add(snapshot);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    showing = false;
  }

  @override
  Stream<WalkNotificationEvent> get events => _controller.stream;
}

/// Native walk notification client. Override with a
/// [FakeWalkNotificationChannel] in tests.
final walkNotificationChannelProvider = Provider<WalkNotificationChannel>(
  (ref) => MethodWalkNotificationChannel(),
);
