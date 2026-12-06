import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/database_provider.dart';
import '../../../core/services/app_paths.dart';
import '../../../core/services/battery_service.dart';
import '../../../core/services/permission_service.dart';
import '../../sensing/data/audio_level_service.dart';
import '../../sensing/data/audio_providers.dart';
import '../../sensing/data/location_providers.dart';
import '../../sensing/data/location_service.dart';
import '../../sensing/domain/reading_gate.dart';
import '../../sensing/domain/rolling_db_window.dart';
import '../../spots/data/spot_providers.dart';
import '../../spots/domain/spot.dart';
import '../data/ar_channel.dart';
import '../data/ar_providers.dart';
import '../data/heading_service.dart';
import '../data/waypoint_repository.dart';
import '../domain/scan_models.dart';

/// A scan ends by itself after this long.
const Duration kMaxScanDuration = Duration(seconds: 60);

/// A manual stop saves the scan only after this long.
const Duration kMinScanDuration = Duration(seconds: 30);

/// Elapsed time is counted in steps of this length.
const Duration kScanTick = Duration(milliseconds: 500);

/// The scan ends early when the battery drops below this percentage.
const int kScanLowBatteryPercent = 15;

/// Title given to a saved scan until the user renames it.
const String kScanSpotTitle = '3D scan';

enum ScanStatus {
  checkingSupport,
  unsupported,
  ready,
  scanning,
  finalizing,
  saved,
  failed,
}

/// Why a scan could not start or was abandoned.
enum ScanFailure {
  cameraPermissionDenied,
  microphoneUnavailable,
  locationUnavailable,

  /// The GPS fix at scan start was less accurate than the reading gate allows.
  weakGps,
  lowBattery,

  /// The native scanner reported an error.
  channelError,

  /// The scan finished but could not be written to the database.
  storageFailed,
}

/// Outcome of [ScanController.stop].
enum ScanStopResult {
  /// The scan was finalized and saved (or the save failed; see state).
  finished,

  /// Less than [kMinScanDuration] has passed. Ask the user, then call
  /// [ScanController.discard] to throw the scan away or keep scanning.
  needsDiscardConfirmation,

  /// No scan is running.
  notScanning,
}

class ScanState {
  const ScanState({
    this.status = ScanStatus.checkingSupport,
    this.elapsed = Duration.zero,
    this.pointCount = 0,
    this.currentDb,
    this.waypointCount = 0,
    this.savedSpotId,
    this.failure,
    this.lowBatteryStop = false,
  });

  final ScanStatus status;

  /// Time since the scan started.
  final Duration elapsed;
  final int pointCount;

  /// Latest windowed sound level, null until the microphone reports one.
  final double? currentDb;
  final int waypointCount;

  /// Set when [status] is [ScanStatus.saved].
  final int? savedSpotId;

  /// Set when [status] is [ScanStatus.failed].
  final ScanFailure? failure;

  /// True when the scan was ended early because the battery was low.
  final bool lowBatteryStop;

  Duration get remaining => kMaxScanDuration - elapsed;

  bool get canStopAndSave => elapsed >= kMinScanDuration;

  ScanState copyWith({
    ScanStatus? status,
    Duration? elapsed,
    int? pointCount,
    double? currentDb,
    int? waypointCount,
    int? savedSpotId,
    ScanFailure? failure,
    bool? lowBatteryStop,
  }) => ScanState(
    status: status ?? this.status,
    elapsed: elapsed ?? this.elapsed,
    pointCount: pointCount ?? this.pointCount,
    currentDb: currentDb ?? this.currentDb,
    waypointCount: waypointCount ?? this.waypointCount,
    savedSpotId: savedSpotId ?? this.savedSpotId,
    failure: failure ?? this.failure,
    lowBatteryStop: lowBatteryStop ?? this.lowBatteryStop,
  );
}

/// Source of the current time for the saved spot. Override in tests.
final scanClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final scanControllerProvider = NotifierProvider<ScanController, ScanState>(
  ScanController.new,
);

/// Runs a 3D scan: checks device support, starts the native scanner, pairs
/// every pose event with the current sound level, and saves one spot with its
/// waypoints when the scan ends.
class ScanController extends Notifier<ScanState> {
  Timer? _timer;
  StreamSubscription<ScanPoseEvent>? _poseSub;
  StreamSubscription<DbStats>? _statsSub;
  StreamSubscription<int>? _batterySub;

  final List<({ScanPoseEvent event, double db})> _samples = [];
  double? _latestDb;
  LocationFix? _fix;
  double? _heading;
  bool _startedAudio = false;
  bool _nativeRunning = false;
  ArChannel? _channel;
  AudioLevelService? _audio;
  bool _busy = false;
  bool _disposed = false;

  @override
  ScanState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _cancelListeners();
      // Best effort: do not leave the native scanner or microphone running.
      if (_nativeRunning) unawaited(_abortNative());
    });
    Future.microtask(checkSupport);
    return const ScanState();
  }

  bool get _active =>
      state.status == ScanStatus.scanning ||
      state.status == ScanStatus.finalizing;

  void _set(ScanState next) {
    if (!_disposed) state = next;
  }

  /// Asks the native side what the device can do. Moves to
  /// [ScanStatus.ready] or [ScanStatus.unsupported].
  Future<void> checkSupport() async {
    if (_busy || _active) return;
    _set(const ScanState());
    ArSupport support;
    try {
      support = await ref.read(arChannelProvider).isSupported();
    } on ArFailure {
      support = ArSupport.none;
    }
    if (_disposed || state.status != ScanStatus.checkingSupport) return;
    _set(
      ScanState(
        status: support.arcore && support.depth
            ? ScanStatus.ready
            : ScanStatus.unsupported,
      ),
    );
  }

  /// Returns from [ScanStatus.failed] or [ScanStatus.saved] to ready.
  void reset() {
    if (state.status == ScanStatus.failed || state.status == ScanStatus.saved) {
      _set(const ScanState(status: ScanStatus.ready));
    }
  }

  /// Starts a scan. Does nothing unless the state is [ScanStatus.ready].
  Future<void> start() async {
    if (state.status != ScanStatus.ready || _busy) return;
    _busy = true;
    try {
      await _start();
    } finally {
      _busy = false;
    }
  }

  Future<void> _start() async {
    _samples.clear();
    _latestDb = null;
    _fix = null;
    _heading = null;

    final permissions = ref.read(permissionServiceProvider);
    var cameraOk = await permissions.isGranted(AppPermission.camera);
    if (!cameraOk) cameraOk = await permissions.request(AppPermission.camera);
    if (!cameraOk) return _fail(ScanFailure.cameraPermissionDenied);

    final battery = ref.read(batteryServiceProvider);
    try {
      if (await battery.getLevel() < kScanLowBatteryPercent) {
        return _fail(ScanFailure.lowBattery);
      }
    } catch (_) {
      // Unknown battery level: do not block the scan.
    }

    final location = await ref.read(locationServiceProvider).currentPosition();
    final fix = location.fix;
    if (fix == null) return _fail(ScanFailure.locationUnavailable);
    if (!const ReadingGate().accept(fix.accuracyMeters)) {
      return _fail(ScanFailure.weakGps);
    }
    _fix = fix;
    _heading = await ref.read(headingServiceProvider).currentHeading();

    final audio = ref.read(audioLevelServiceProvider);
    if (!audio.isRunning) {
      final result = await audio.start();
      if (result == AudioStartResult.permissionDenied ||
          result == AudioStartResult.failed) {
        return _fail(ScanFailure.microphoneUnavailable);
      }
      _startedAudio = true;
    }
    _statsSub = audio.stats.listen(_onStats, onError: (_) {});

    final ArChannel channel = ref.read(arChannelProvider);
    _channel = channel;
    _audio = audio;
    _poseSub = channel.poseEvents().listen(_onPose, onError: _onPoseError);
    try {
      await channel.startScan();
      _nativeRunning = true;
    } on ArFailure {
      await _cancelListeners();
      await _stopAudioIfOwned();
      return _fail(ScanFailure.channelError);
    }

    _batterySub = battery.levelStream.listen(_onBattery, onError: (_) {});
    _timer = Timer.periodic(kScanTick, (_) => _onTick());
    _set(const ScanState(status: ScanStatus.scanning));
  }

  /// Ends the scan. Under [kMinScanDuration] nothing happens except
  /// [ScanStopResult.needsDiscardConfirmation]; call [discard] to confirm.
  Future<ScanStopResult> stop() async {
    if (state.status != ScanStatus.scanning || _busy) {
      return ScanStopResult.notScanning;
    }
    if (!state.canStopAndSave) return ScanStopResult.needsDiscardConfirmation;
    await _finalize();
    return ScanStopResult.finished;
  }

  /// Throws the running scan away without saving anything.
  Future<void> discard() async {
    if (state.status != ScanStatus.scanning || _busy) return;
    _busy = true;
    try {
      await _cancelListeners();
      ScanResult? result;
      try {
        _nativeRunning = false;
        result = await ref.read(arChannelProvider).stopScan();
      } on ArFailure {
        // Nothing to clean up if the scanner could not stop.
      }
      if (result != null) await _deleteFile(result.glbPath);
      await _stopAudioIfOwned();
      _samples.clear();
      _set(const ScanState(status: ScanStatus.ready));
    } finally {
      _busy = false;
    }
  }

  void _onStats(DbStats stats) {
    _latestDb = stats.leq;
    if (state.status == ScanStatus.scanning) {
      _set(state.copyWith(currentDb: stats.leq));
    }
  }

  void _onPose(ScanPoseEvent event) {
    if (state.status != ScanStatus.scanning) return;
    final db = _latestDb;
    // Only tracked poses with a known sound level become waypoints.
    if (event.trackingState == 'TRACKING' && db != null) {
      _samples.add((event: event, db: db));
    }
    _set(
      state.copyWith(
        pointCount: event.pointCount,
        waypointCount: _samples.length,
      ),
    );
  }

  void _onPoseError(Object error, StackTrace stackTrace) {
    if (state.status == ScanStatus.scanning) {
      unawaited(_abortWithFailure(ScanFailure.channelError));
    }
  }

  void _onBattery(int level) {
    if (level < kScanLowBatteryPercent &&
        state.status == ScanStatus.scanning &&
        !_busy) {
      unawaited(_finalize(lowBattery: true));
    }
  }

  void _onTick() {
    if (state.status != ScanStatus.scanning || _busy) return;
    final elapsed = state.elapsed + kScanTick;
    _set(state.copyWith(elapsed: elapsed));
    if (elapsed >= kMaxScanDuration) unawaited(_finalize());
  }

  Future<void> _finalize({bool lowBattery = false}) async {
    if (_busy || state.status != ScanStatus.scanning) return;
    _busy = true;
    String? writtenPath;
    try {
      await _cancelListeners();
      _set(state.copyWith(status: ScanStatus.finalizing));

      ScanResult result;
      try {
        _nativeRunning = false;
        result = await ref.read(arChannelProvider).stopScan();
      } on ArFailure {
        await _stopAudioIfOwned();
        return _fail(ScanFailure.channelError);
      }
      writtenPath = result.glbPath;
      await _stopAudioIfOwned();

      try {
        final id = await _save(result);
        _set(
          state.copyWith(
            status: ScanStatus.saved,
            savedSpotId: id,
            lowBatteryStop: lowBattery,
          ),
        );
      } catch (_) {
        await _deleteFile(writtenPath);
        _fail(ScanFailure.storageFailed);
      }
    } finally {
      _busy = false;
    }
  }

  /// Stores the spot and its waypoints in one database transaction.
  Future<int> _save(ScanResult result) async {
    final paths = await ref.read(appPathsProvider.future);
    final spots = await ref.read(spotRepositoryProvider.future);
    final waypoints = ref.read(waypointRepositoryProvider);
    final fix = _fix!;
    final samples = List.of(_samples);

    final dbAvg = samples.isEmpty
        ? _latestDb
        : _energyAverage(samples.map((s) => s.db));

    return ref.read(databaseProvider).transaction(() async {
      final spot = await spots.create(
        Spot(
          title: kScanSpotTitle,
          latitude: fix.latitude,
          longitude: fix.longitude,
          headingDeg: _heading,
          dbAvg: dbAvg,
          glbPath: paths.toRelative(result.glbPath),
          glbSizeBytes: result.sizeBytes,
          createdAt: ref.read(scanClockProvider)(),
        ),
      );
      await waypoints.insertAll([
        for (final s in samples)
          Waypoint(
            spotId: spot.id!,
            x: s.event.x,
            y: s.event.y,
            z: s.event.z,
            dbValue: s.db,
            offsetMs: s.event.offsetMs,
          ),
      ]);
      return spot.id!;
    });
  }

  /// Energy (logarithmic) mean of dB values.
  double _energyAverage(Iterable<double> values) {
    var sum = 0.0;
    var count = 0;
    for (final v in values) {
      sum += math.pow(10, v / 10);
      count++;
    }
    return 10 * math.log(sum / count) / math.ln10;
  }

  Future<void> _abortWithFailure(ScanFailure failure) async {
    if (_busy) return;
    _busy = true;
    try {
      await _cancelListeners();
      try {
        _nativeRunning = false;
        final result = await ref.read(arChannelProvider).stopScan();
        await _deleteFile(result.glbPath);
      } on ArFailure {
        // The scanner is already broken; nothing more to stop.
      }
      await _stopAudioIfOwned();
      _fail(failure);
    } finally {
      _busy = false;
    }
  }

  Future<void> _abortNative() async {
    _nativeRunning = false;
    try {
      await _channel?.stopScan();
    } catch (_) {}
    try {
      if (_startedAudio) await _audio?.stop();
    } catch (_) {}
  }

  void _fail(ScanFailure failure) {
    _samples.clear();
    _set(ScanState(status: ScanStatus.failed, failure: failure));
  }

  Future<void> _stopAudioIfOwned() async {
    if (!_startedAudio) return;
    _startedAudio = false;
    await ref.read(audioLevelServiceProvider).stop();
  }

  Future<void> _deleteFile(String absolutePath) async {
    try {
      final file = File(absolutePath);
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  Future<void> _cancelListeners() async {
    _timer?.cancel();
    _timer = null;
    final subs = [_poseSub, _statsSub, _batterySub];
    _poseSub = _statsSub = _batterySub = null;
    for (final s in subs) {
      await s?.cancel();
    }
  }
}
