import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart' as db;
import '../../../core/services/battery_service.dart';
import '../../sensing/data/audio_level_service.dart';
import '../../sensing/data/audio_providers.dart';
import '../../sensing/data/location_providers.dart';
import '../../sensing/data/location_service.dart';
import '../../sensing/domain/paired_reading.dart';
import '../../sensing/domain/reading_gate.dart';
import '../../sensing/domain/rolling_db_window.dart';
import '../data/walk_providers.dart';

/// Time between two logged readings.
const Duration kLogInterval = Duration(seconds: 3);

/// Logging pauses while the battery is below this percentage.
const int kLowBatteryPercent = 15;

enum WalkStatus { idle, running, pausedLowBattery, error }

/// Why a walk could not start or had to stop.
enum WalkError {
  microphoneUnavailable,
  locationUnavailable,
  permissionDenied,
  storageFailed,
}

class WalkState {
  const WalkState({
    this.status = WalkStatus.idle,
    this.sessionId,
    this.startedAt,
    this.saved = 0,
    this.rejected = 0,
    this.consecutiveRejected = 0,
    this.error,
  });

  final WalkStatus status;

  /// Id of the open session; null when no session is open.
  final int? sessionId;
  final DateTime? startedAt;

  /// Readings stored in the current (or last) walk.
  final int saved;

  /// Readings dropped by the accuracy gate in the current (or last) walk.
  final int rejected;

  /// Rejections since the last saved reading. A UI can show a weak GPS
  /// warning when this grows.
  final int consecutiveRejected;

  /// Set when [status] is [WalkStatus.error].
  final WalkError? error;

  bool get isActive =>
      status == WalkStatus.running || status == WalkStatus.pausedLowBattery;

  WalkState copyWith({
    WalkStatus? status,
    int? sessionId,
    DateTime? startedAt,
    int? saved,
    int? rejected,
    int? consecutiveRejected,
    WalkError? error,
  }) => WalkState(
    status: status ?? this.status,
    sessionId: sessionId ?? this.sessionId,
    startedAt: startedAt ?? this.startedAt,
    saved: saved ?? this.saved,
    rejected: rejected ?? this.rejected,
    consecutiveRejected: consecutiveRejected ?? this.consecutiveRejected,
    error: error ?? this.error,
  );
}

/// Source of the current time. Override in tests.
final walkClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Accuracy gate applied to every reading.
final readingGateProvider = Provider<ReadingGate>((ref) => const ReadingGate());

final walkControllerProvider = NotifierProvider<WalkController, WalkState>(
  WalkController.new,
);

/// Runs a walk: starts the sensors, then every [kLogInterval] pairs the
/// latest windowed dB with the latest GPS fix and stores it when the fix is
/// accurate enough.
class WalkController extends Notifier<WalkState> {
  Timer? _timer;
  StreamSubscription<DbStats>? _statsSub;
  StreamSubscription<LocationFix>? _positionSub;
  StreamSubscription<int>? _batterySub;
  DbStats? _latestStats;
  LocationFix? _latestFix;
  bool _starting = false;
  bool _ticking = false;

  @override
  WalkState build() {
    ref.onDispose(_cancelListeners);
    return const WalkState();
  }

  /// Starts a walk. Does nothing when one is already running.
  Future<void> start() async {
    if (state.isActive || _starting) return;
    _starting = true;
    final audio = ref.read(audioLevelServiceProvider);
    try {
      _latestStats = null;
      _latestFix = null;

      final audioResult = await audio.start();
      if (audioResult == AudioStartResult.permissionDenied) {
        return _fail(WalkError.permissionDenied);
      }
      if (audioResult == AudioStartResult.failed) {
        return _fail(WalkError.microphoneUnavailable);
      }

      final positions = await ref.read(locationServiceProvider).positions();
      if (!positions.isSuccess) {
        _ignoreErrors(audio.stop());
        return _fail(
          positions.failure == LocationFailure.permissionDenied
              ? WalkError.permissionDenied
              : WalkError.locationUnavailable,
        );
      }

      final startedAt = ref.read(walkClockProvider)();
      final sessionId = await ref
          .read(walkRepositoryProvider)
          .createSession(startedAt);

      _statsSub = audio.stats.listen((s) => _latestStats = s, onError: (_) {});
      _positionSub = positions.stream!.listen(
        (f) => _latestFix = f,
        onError: (_) {},
      );
      _batterySub = ref
          .read(batteryServiceProvider)
          .levelStream
          .listen(_onBattery, onError: (_) {});
      _timer = Timer.periodic(kLogInterval, (_) => _tick());

      state = WalkState(
        status: WalkStatus.running,
        sessionId: sessionId,
        startedAt: startedAt,
      );
    } catch (_) {
      _releaseSensors();
      _fail(WalkError.storageFailed);
    } finally {
      _starting = false;
    }
  }

  /// Stops the walk and closes its session with distance and average dB.
  /// Returns the closed session, or null when no walk was active.
  ///
  /// The state returns to idle right away, so a second call while the
  /// session is being closed does nothing. The sensors are released without
  /// waiting for the platform: on some devices the microphone cancel
  /// completes late or never, and that must not keep the walk open.
  Future<db.WalkSession?> stop() async {
    final id = state.sessionId;
    if (id == null) return null;
    final endedAt = ref.read(walkClockProvider)();
    state = WalkState(
      saved: state.saved,
      rejected: state.rejected,
      startedAt: state.startedAt,
    );
    _releaseSensors();
    return ref.read(walkRepositoryProvider).closeSession(id, endedAt);
  }

  void _fail(WalkError error) {
    state = WalkState(status: WalkStatus.error, error: error);
  }

  void _onBattery(int level) {
    if (level < kLowBatteryPercent) {
      if (state.status == WalkStatus.running) {
        state = state.copyWith(status: WalkStatus.pausedLowBattery);
      }
    } else if (state.status == WalkStatus.pausedLowBattery) {
      state = state.copyWith(status: WalkStatus.running);
    }
  }

  Future<void> _tick() async {
    if (_ticking || state.status != WalkStatus.running) return;
    final stats = _latestStats;
    final fix = _latestFix;
    final id = state.sessionId;
    if (stats == null || fix == null || id == null) return;

    if (!ref.read(readingGateProvider).accept(fix.accuracyMeters)) {
      state = state.copyWith(
        rejected: state.rejected + 1,
        consecutiveRejected: state.consecutiveRejected + 1,
      );
      return;
    }

    _ticking = true;
    try {
      await ref
          .read(readingRepositoryProvider)
          .insert(
            PairedReading(
              lat: fix.latitude,
              lon: fix.longitude,
              accuracyM: fix.accuracyMeters,
              dbAvg: stats.leq,
              dbMin: stats.min,
              dbMax: stats.max,
              recordedAt: ref.read(walkClockProvider)(),
            ),
            sessionId: id,
          );
      state = state.copyWith(saved: state.saved + 1, consecutiveRejected: 0);
    } catch (_) {
      _releaseSensors();
      state = WalkState(
        status: WalkStatus.error,
        error: WalkError.storageFailed,
        sessionId: id,
        startedAt: state.startedAt,
        saved: state.saved,
        rejected: state.rejected,
      );
    } finally {
      _ticking = false;
    }
  }

  /// Cancels the timer and sensor subscriptions and stops the microphone.
  /// The cancels are issued now but not awaited, so a platform that is slow
  /// to confirm cannot block the caller.
  void _releaseSensors() {
    _ignoreErrors(_cancelListeners());
    _ignoreErrors(ref.read(audioLevelServiceProvider).stop());
  }

  static void _ignoreErrors(Future<void> future) {
    unawaited(future.catchError((Object _) {}));
  }

  Future<void> _cancelListeners() async {
    _timer?.cancel();
    _timer = null;
    final subs = [_statsSub, _positionSub, _batterySub];
    _statsSub = _positionSub = _batterySub = null;
    await Future.wait([
      for (final s in subs)
        if (s != null) s.cancel(),
    ]);
  }
}
