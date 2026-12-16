import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/app_router.dart';
import '../../sensing/data/audio_providers.dart';
import '../../sensing/domain/rolling_db_window.dart';
import '../../sensing/presentation/live_meter.dart';
import '../data/walk_notification_channel.dart';
import 'walk_controller.dart';

/// Time between two time-tick updates of the live walk notification.
/// Status, saved and rejected changes are pushed at once. Override in tests.
final walkNotificationUpdateIntervalProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 1),
);

/// Starts the live walk notification for the walk being started.
///
/// [WalkController.start] calls [show] before it opens the position stream,
/// so the walk knows whether the native service keeps the app in the
/// foreground. [WalkNotificationSync] reuses the same result when the walk
/// becomes active and calls [reset] when the walk ends.
class WalkNotificationStarter {
  WalkNotificationStarter(this._channel);

  final WalkNotificationChannel _channel;

  Future<bool>? _pending;

  /// Bumped by [reset], so a start that finishes after it is undone.
  int _generation = 0;

  /// Starts the notification with a running snapshot at zero time and
  /// returns whether it is shown. Repeated calls return the same result
  /// until [reset]. Never throws.
  Future<bool> show() => _pending ??= _start();

  Future<bool> _start() async {
    final generation = _generation;
    var shown = false;
    try {
      shown = await _channel.start(
        const WalkNotificationSnapshot(
          status: WalkNotificationStatus.running,
          elapsed: Duration.zero,
        ),
      );
    } catch (_) {
      shown = false;
    }
    if (generation != _generation) {
      // The walk ended while the service was starting.
      if (shown) _stopQuietly(_channel);
      return false;
    }
    return shown;
  }

  /// Removes the notification (when one was requested) and forgets the
  /// result, so the next walk starts a new one.
  void reset() {
    if (_pending == null) return;
    _generation++;
    _pending = null;
    _stopQuietly(_channel);
  }

  static void _stopQuietly(WalkNotificationChannel channel) {
    unawaited(channel.stop().catchError((Object _) {}));
  }
}

/// Shared [WalkNotificationStarter] over [walkNotificationChannelProvider].
final walkNotificationStarterProvider = Provider<WalkNotificationStarter>(
  (ref) => WalkNotificationStarter(ref.watch(walkNotificationChannelProvider)),
);

/// Keeps the native live walk notification in step with the walk.
///
/// The state is true while the notification is shown for an active walk.
/// [AsfApp] keeps this provider alive for the whole app run.
final walkNotificationSyncProvider =
    NotifierProvider<WalkNotificationSync, bool>(WalkNotificationSync.new);

/// Maps the walk to the notification ([WalkNotificationChannel]):
/// - When the walk becomes active, the notification is started through
///   [WalkNotificationStarter] (normally already done by
///   [WalkController.start]).
/// - While the walk is active, the values are pushed at most once per
///   [walkNotificationUpdateIntervalProvider] and at once when the status,
///   saved or rejected counts change. Time comes from [walkClockProvider],
///   LEQ from [liveDbStatsProvider] and NOW from [liveNowDbProvider].
/// - When the walk is no longer active, the notification is stopped.
/// - Notification keys drive the [WalkController]; a tap on the body opens
///   the Walk receiver.
class WalkNotificationSync extends Notifier<bool> {
  /// Bumped on every teardown, so an activation that finishes late is
  /// dropped.
  int _generation = 0;

  Timer? _timer;
  StreamSubscription<WalkNotificationEvent>? _eventsSub;
  ProviderSubscription<AsyncValue<DbStats>>? _statsSub;
  ProviderSubscription<AsyncValue<double?>>? _nowSub;
  double? _leqDb;
  double? _nowDb;
  WalkNotificationSnapshot? _lastSent;

  @override
  bool build() {
    ref.listen<WalkState>(walkControllerProvider, _onWalk);
    ref.onDispose(_release);
    return false;
  }

  void _onWalk(WalkState? previous, WalkState next) {
    if (!next.isActive) {
      _teardown();
      return;
    }
    if (previous == null || !previous.isActive) {
      unawaited(_activate());
      return;
    }
    if (previous.status != next.status ||
        previous.saved != next.saved ||
        previous.rejected != next.rejected) {
      _push();
    }
  }

  Future<void> _activate() async {
    final generation = _generation;
    final shown = await ref.read(walkNotificationStarterProvider).show();
    if (!shown || !ref.mounted || generation != _generation) return;
    _listenLevels();
    _eventsSub = ref
        .read(walkNotificationChannelProvider)
        .events
        .listen(_onEvent, onError: (_) {});
    state = true;
    _push();
    _timer = Timer.periodic(
      ref.read(walkNotificationUpdateIntervalProvider),
      (_) => _push(),
    );
  }

  /// Sends the current values unless they equal the last ones sent.
  void _push() {
    if (!state) return;
    final snapshot = _snapshot(ref.read(walkControllerProvider));
    if (snapshot == _lastSent) return;
    _lastSent = snapshot;
    final channel = ref.read(walkNotificationChannelProvider);
    unawaited(channel.update(snapshot).catchError((Object _) {}));
  }

  WalkNotificationSnapshot _snapshot(WalkState walk) {
    final status = switch (walk.status) {
      WalkStatus.paused => WalkNotificationStatus.paused,
      WalkStatus.pausedVehicle => WalkNotificationStatus.pausedVehicle,
      WalkStatus.pausedLowBattery => WalkNotificationStatus.pausedLowBattery,
      _ => WalkNotificationStatus.running,
    };
    return WalkNotificationSnapshot(
      status: status,
      elapsed: walk.elapsedAt(ref.read(walkClockProvider)()),
      leqDb: _leqDb,
      nowDb: _nowDb,
      saved: walk.saved,
      rejected: walk.rejected,
    );
  }

  void _listenLevels() {
    _statsSub ??= ref.listen<AsyncValue<DbStats>>(
      liveDbStatsProvider,
      (_, next) => _leqDb = next.value?.leq,
      fireImmediately: true,
    );
    _nowSub ??= ref.listen<AsyncValue<double?>>(
      liveNowDbProvider,
      (_, next) => _nowDb = next.value,
      fireImmediately: true,
    );
  }

  void _onEvent(WalkNotificationEvent event) {
    final controller = ref.read(walkControllerProvider.notifier);
    switch (event) {
      case WalkNotificationEvent.pause:
        controller.pause();
      case WalkNotificationEvent.resume:
        controller.resume();
      case WalkNotificationEvent.stop:
        unawaited(controller.stop().then((_) {}, onError: (Object _) {}));
      case WalkNotificationEvent.open:
        _openWalk();
    }
  }

  /// Shows the Walk receiver, unless it is already on top.
  void _openWalk() {
    final router = ref.read(appRouterProvider);
    if (router.state.matchedLocation == AppRoutes.walk) return;
    router.push(AppRoutes.walk);
  }

  /// Stops the notification (when one was requested) and forgets the walk.
  void _teardown() {
    _release();
    ref.read(walkNotificationStarterProvider).reset();
    if (state) state = false;
  }

  /// Cancels timers and subscriptions without touching the notification.
  /// Also runs when the provider is disposed.
  void _release() {
    _generation++;
    _timer?.cancel();
    _timer = null;
    final events = _eventsSub;
    _eventsSub = null;
    if (events != null) unawaited(events.cancel());
    _statsSub?.close();
    _statsSub = null;
    _nowSub?.close();
    _nowSub = null;
    _leqDb = null;
    _nowDb = null;
    _lastSent = null;
  }
}
