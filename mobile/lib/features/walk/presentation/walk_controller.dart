import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart' as db;
import '../../../core/services/battery_service.dart';
import '../../../core/services/permission_service.dart';
import '../../sensing/data/audio_level_service.dart';
import '../../sensing/data/audio_providers.dart';
import '../../sensing/data/location_providers.dart';
import '../../sensing/data/location_service.dart';
import '../../sensing/data/motion_service.dart';
import '../../sensing/domain/fix_filter.dart';
import '../../sensing/domain/paired_reading.dart';
import '../../sensing/domain/reading_gate.dart';
import '../../sensing/domain/rolling_db_window.dart';
import '../data/walk_providers.dart';
import 'walk_notification_sync.dart';

/// Time between two logged readings.
const Duration kLogInterval = Duration(seconds: 3);

/// Logging pauses while the battery is below this percentage.
const int kLowBatteryPercent = 15;

/// Speed in m/s (about 29 km/h, faster than a bike) above which a running
/// walk pauses for vehicle travel.
const double kVehicleSpeedMps = 8.0;

/// How long every fix must stay at or below [kVehicleSpeedMps] before a
/// vehicle pause lifts.
const Duration kVehicleResumeAfter = Duration(seconds: 20);

/// [paused] is a pause the user asked for; [pausedLowBattery] is applied
/// and lifted automatically by the battery level; [pausedVehicle] is applied
/// when an accepted fix is faster than [kVehicleSpeedMps] and lifted after
/// [kVehicleResumeAfter] at walking speed. All keep the session open and the
/// sensors running, and none saves readings.
enum WalkStatus {
  idle,
  running,
  paused,
  pausedLowBattery,
  pausedVehicle,
  error,
}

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
    this.pausedDuration = Duration.zero,
    this.pausedAt,
  });

  final WalkStatus status;

  /// Id of the open session; null when no session is open.
  final int? sessionId;
  final DateTime? startedAt;

  /// Readings stored in the current (or last) walk.
  final int saved;

  /// Readings dropped by the speed or accuracy gate in the current (or last)
  /// walk.
  final int rejected;

  /// Rejections since the last saved reading. A UI can show a weak GPS
  /// warning when this grows.
  final int consecutiveRejected;

  /// Set when [status] is [WalkStatus.error].
  final WalkError? error;

  /// Total length of the manual and vehicle pauses that have already ended.
  final Duration pausedDuration;

  /// When the current manual or vehicle pause began; null unless [status]
  /// is [WalkStatus.paused] or [WalkStatus.pausedVehicle].
  final DateTime? pausedAt;

  /// True while a session is open: running or paused for any reason.
  bool get isActive =>
      status == WalkStatus.running ||
      status == WalkStatus.paused ||
      status == WalkStatus.pausedLowBattery ||
      status == WalkStatus.pausedVehicle;

  /// True while the user has paused the walk.
  bool get isPaused => status == WalkStatus.paused;

  /// True while the walk is paused because of vehicle speed.
  bool get isPausedForVehicle => status == WalkStatus.pausedVehicle;

  /// Walk time at [now], excluding manual and vehicle pauses. Frozen while
  /// paused that way.
  /// Zero when the walk has no start time.
  Duration elapsedAt(DateTime now) {
    final start = startedAt;
    if (start == null) return Duration.zero;
    final end = pausedAt ?? now;
    final elapsed = end.difference(start) - pausedDuration;
    return elapsed.isNegative ? Duration.zero : elapsed;
  }

  /// Copies this state. [pausedAt] can only be replaced here; pass
  /// [clearPausedAt] to set it to null.
  WalkState copyWith({
    WalkStatus? status,
    int? sessionId,
    DateTime? startedAt,
    int? saved,
    int? rejected,
    int? consecutiveRejected,
    WalkError? error,
    Duration? pausedDuration,
    DateTime? pausedAt,
    bool clearPausedAt = false,
  }) => WalkState(
    status: status ?? this.status,
    sessionId: sessionId ?? this.sessionId,
    startedAt: startedAt ?? this.startedAt,
    saved: saved ?? this.saved,
    rejected: rejected ?? this.rejected,
    consecutiveRejected: consecutiveRejected ?? this.consecutiveRejected,
    error: error ?? this.error,
    pausedDuration: pausedDuration ?? this.pausedDuration,
    pausedAt: clearPausedAt ? null : (pausedAt ?? this.pausedAt),
  );
}

/// Source of the current time. Override in tests.
final walkClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Accuracy gate applied to every reading.
final readingGateProvider = Provider<ReadingGate>((ref) => const ReadingGate());

final walkControllerProvider = NotifierProvider<WalkController, WalkState>(
  WalkController.new,
);

/// Runs a walk: starts the sensors, passes every GPS fix through the speed
/// gate and stationary filter ([FixFilter]), then every [kLogInterval] pairs
/// the latest windowed dB and instant NOW level with the latest filtered fix
/// and stores it when the fix is accurate enough. A fix rejected by the gate
/// counts as a rejected reading.
///
/// Every accepted fix is also checked for vehicle speed (Doppler when valid,
/// otherwise the speed implied by the previous accepted fix): above
/// [kVehicleSpeedMps] a running walk switches to
/// [WalkStatus.pausedVehicle] at once and returns to running after
/// [kVehicleResumeAfter] of accepted fixes at or below it.
class WalkController extends Notifier<WalkState> {
  Timer? _timer;
  StreamSubscription<DbStats>? _statsSub;
  StreamSubscription<double?>? _nowSub;
  StreamSubscription<LocationFix>? _positionSub;
  StreamSubscription<int>? _batterySub;
  StreamSubscription<bool>? _motionSub;
  final FixFilter _filter = FixFilter();
  DbStats? _latestStats;
  double? _latestNowDb;

  /// Latest filtered fix; null before the first fix or when the latest fix
  /// was rejected by the speed gate ([_latestRejected]).
  LocationFix? _latestFix;
  bool _latestRejected = false;

  /// Whether the device is lying still; false until the motion service
  /// reports, so no fix is pinned before then.
  bool _still = false;

  /// Clock time of the first accepted slow fix in the current run of slow
  /// fixes during a vehicle pause; null when there is none.
  DateTime? _slowSince;
  bool _starting = false;
  bool _ticking = false;
  bool _lowBattery = false;

  /// Set when the notification permission was denied in this app run, so
  /// it is not asked again until the app restarts.
  bool _notificationsDenied = false;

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
      _latestNowDb = null;
      _latestFix = null;
      _latestRejected = false;
      _still = false;
      _slowSince = null;
      _filter.reset();
      _lowBattery = false;

      await _requestNotificationPermission();
      final audioResult = await audio.start();
      if (audioResult == AudioStartResult.permissionDenied) {
        return _fail(WalkError.permissionDenied);
      }
      if (audioResult == AudioStartResult.failed) {
        return _fail(WalkError.microphoneUnavailable);
      }

      var positions = await ref.read(locationServiceProvider).positions();
      if (!positions.isSuccess) {
        _ignoreErrors(audio.stop());
        return _fail(
          positions.failure == LocationFailure.permissionDenied
              ? WalkError.permissionDenied
              : WalkError.locationUnavailable,
        );
      }
      // The stream above is not listened to yet. When the live walk
      // notification is shown, its service keeps the app in the foreground,
      // so the walk reads positions without the geolocator notification;
      // otherwise that notification stays as the fallback. Each walk starts
      // a fresh notification.
      final notification = ref.read(walkNotificationStarterProvider)..reset();
      if (await notification.show()) {
        final quiet = await ref
            .read(walkNotificationLocationServiceProvider)
            .positions();
        if (quiet.isSuccess) positions = quiet;
      }

      final startedAt = ref.read(walkClockProvider)();
      final sessionId = await ref
          .read(walkRepositoryProvider)
          .createSession(startedAt);

      _statsSub = audio.stats.listen((s) => _latestStats = s, onError: (_) {});
      _nowSub = audio.nowDb.listen(
        (db) => _latestNowDb = db != null && db.isFinite ? db : null,
        onError: (_) {},
      );
      _positionSub = positions.stream!.listen(_onFix, onError: (_) {});
      _motionSub = ref
          .read(motionServiceProvider)
          .still
          .listen((still) => _still = still, onError: (_) {});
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
  ///
  /// Works from any active status, including [WalkStatus.paused] and
  /// [WalkStatus.pausedVehicle]; a pause still in progress is added to
  /// [WalkState.pausedDuration].
  Future<db.WalkSession?> stop() async {
    final id = state.sessionId;
    if (id == null) return null;
    final endedAt = ref.read(walkClockProvider)();
    state = WalkState(
      saved: state.saved,
      rejected: state.rejected,
      startedAt: state.startedAt,
      pausedDuration: _pausedTotal(endedAt),
    );
    _releaseSensors();
    return ref.read(walkRepositoryProvider).closeSession(id, endedAt);
  }

  /// Pauses the walk. The session stays open and the sensors keep running
  /// for the live display, but no readings are saved and the elapsed time
  /// stops. Does nothing unless the walk is running or paused for low
  /// battery or vehicle speed; a vehicle pause becomes a manual pause that
  /// continues the frozen time.
  void pause() {
    final status = state.status;
    if (status != WalkStatus.running &&
        status != WalkStatus.pausedLowBattery &&
        status != WalkStatus.pausedVehicle) {
      return;
    }
    if (status == WalkStatus.pausedVehicle) _resetFixFilter();
    state = state.copyWith(
      status: WalkStatus.paused,
      pausedAt: state.pausedAt ?? ref.read(walkClockProvider)(),
    );
  }

  /// Resumes a paused walk in the same session. When the battery is still
  /// low the walk goes to [WalkStatus.pausedLowBattery] instead of running.
  /// Does nothing unless the walk is paused.
  void resume() {
    if (state.status != WalkStatus.paused) return;
    state = state.copyWith(
      status: _lowBattery ? WalkStatus.pausedLowBattery : WalkStatus.running,
      pausedDuration: _pausedTotal(ref.read(walkClockProvider)()),
      clearPausedAt: true,
    );
  }

  /// Finished pauses plus the current one up to [now].
  Duration _pausedTotal(DateTime now) {
    final since = state.pausedAt;
    if (since == null) return state.pausedDuration;
    return state.pausedDuration + now.difference(since);
  }

  /// Asks for the optional notification permission when it is missing and
  /// was not denied earlier in this app run. Never fails the walk.
  Future<void> _requestNotificationPermission() async {
    if (_notificationsDenied) return;
    try {
      final permissions = ref.read(permissionServiceProvider);
      if (await permissions.isGranted(AppPermission.notifications)) return;
      if (!await permissions.request(AppPermission.notifications)) {
        _notificationsDenied = true;
      }
    } catch (_) {
      _notificationsDenied = true;
    }
  }

  void _fail(WalkError error) {
    state = WalkState(status: WalkStatus.error, error: error);
  }

  /// Applies and lifts the low battery pause. A manual or vehicle pause is
  /// left alone; leaving it uses the latest battery level.
  void _onBattery(int level) {
    _lowBattery = level < kLowBatteryPercent;
    if (_lowBattery) {
      if (state.status == WalkStatus.running) {
        state = state.copyWith(status: WalkStatus.pausedLowBattery);
      }
    } else if (state.status == WalkStatus.pausedLowBattery) {
      state = state.copyWith(status: WalkStatus.running);
    }
  }

  /// Filters a raw fix, keeps it for the next reading and applies or lifts
  /// the vehicle pause.
  void _onFix(LocationFix raw) {
    final result = _filter.process(raw, still: _still);
    final fix = result.fix;
    _latestFix = fix;
    _latestRejected = fix == null;
    if (fix == null) {
      // A rejected fix does not count as slow.
      _slowSince = null;
      return;
    }
    final speed = result.gate.speedMps;
    switch (state.status) {
      case WalkStatus.running:
        if (speed != null && speed > kVehicleSpeedMps) _enterVehiclePause();
      case WalkStatus.pausedVehicle:
        _trackVehicleResume(speed);
      default:
        break;
    }
  }

  void _enterVehiclePause() {
    _resetFixFilter();
    _latestFix = null;
    _latestRejected = false;
    state = state.copyWith(
      status: WalkStatus.pausedVehicle,
      pausedAt: ref.read(walkClockProvider)(),
    );
  }

  /// Lifts the vehicle pause once accepted fixes have stayed at or below
  /// [kVehicleSpeedMps] for [kVehicleResumeAfter]. A fix without a speed
  /// (the first after a filter reset) neither starts nor breaks the run.
  void _trackVehicleResume(double? speed) {
    if (speed == null) return;
    if (speed > kVehicleSpeedMps) {
      _slowSince = null;
      return;
    }
    final now = ref.read(walkClockProvider)();
    final since = _slowSince ??= now;
    if (now.difference(since) < kVehicleResumeAfter) return;
    _resetFixFilter();
    state = state.copyWith(
      status: _lowBattery ? WalkStatus.pausedLowBattery : WalkStatus.running,
      pausedDuration: _pausedTotal(now),
      clearPausedAt: true,
    );
  }

  /// Starts the fix filter over, so fixes from before a vehicle pause
  /// change are not used as the speed reference.
  void _resetFixFilter() {
    _filter.reset();
    _slowSince = null;
  }

  Future<void> _tick() async {
    if (_ticking || state.status != WalkStatus.running) return;
    final stats = _latestStats;
    final fix = _latestFix;
    final id = state.sessionId;
    if (stats == null || id == null) return;
    if (fix == null && !_latestRejected) return;

    if (fix == null ||
        !ref.read(readingGateProvider).accept(fix.accuracyMeters)) {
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
              nowDb: _latestNowDb,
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
        pausedDuration: state.pausedDuration,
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
    final subs = [_statsSub, _nowSub, _positionSub, _batterySub, _motionSub];
    _statsSub = _nowSub = _positionSub = _batterySub = null;
    _motionSub = null;
    await Future.wait([
      for (final s in subs)
        if (s != null) s.cancel(),
    ]);
  }
}
