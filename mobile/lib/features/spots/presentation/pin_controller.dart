import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/app_paths.dart';
import '../../sensing/data/audio_level_service.dart';
import '../../sensing/data/audio_providers.dart';
import '../../sensing/data/location_providers.dart';
import '../../sensing/data/location_service.dart';
import '../../sensing/domain/reading_gate.dart';
import '../../sensing/domain/rolling_db_window.dart';
import '../data/photo_service.dart';
import '../data/spot_providers.dart';
import '../domain/spot.dart';
import '../domain/spot_tag.dart';

/// Why a pin action failed. The screen maps each value to a message.
enum PinError {
  microphoneDenied,
  audioFailed,
  noReading,
  locationPermissionDenied,
  locationServiceDisabled,
  locationUnavailable,
  poorAccuracy,
  cameraDenied,
  photoFailed,
  saveFailed,
}

/// State of the quick pin screen.
class PinState {
  const PinState({
    this.stats,
    this.tag,
    this.photoPath,
    this.isSaving = false,
    this.isCapturingPhoto = false,
    this.saved,
    this.error,
    this.accuracyMeters,
  });

  /// Latest windowed sound level, or null before the first sample.
  final DbStats? stats;
  final SpotTag? tag;

  /// Photo path relative to the documents directory.
  final String? photoPath;
  final bool isSaving;
  final bool isCapturingPhoto;

  /// The stored spot once saving succeeded.
  final Spot? saved;
  final PinError? error;

  /// Accuracy of the rejected fix when [error] is [PinError.poorAccuracy].
  final double? accuracyMeters;

  bool get canSave => !isSaving && saved == null;

  PinState copyWith({
    DbStats? stats,
    SpotTag? Function()? tag,
    String? Function()? photoPath,
    bool? isSaving,
    bool? isCapturingPhoto,
    Spot? saved,
    PinError? Function()? error,
    double? accuracyMeters,
  }) {
    return PinState(
      stats: stats ?? this.stats,
      tag: tag == null ? this.tag : tag(),
      photoPath: photoPath == null ? this.photoPath : photoPath(),
      isSaving: isSaving ?? this.isSaving,
      isCapturingPhoto: isCapturingPhoto ?? this.isCapturingPhoto,
      saved: saved ?? this.saved,
      error: error == null ? this.error : error(),
      accuracyMeters: accuracyMeters ?? this.accuracyMeters,
    );
  }
}

/// Drives the quick pin screen: measures the sound level, takes a GPS fix,
/// optionally a photo, and stores the spot.
///
/// Starts the audio service if it is not already running and stops it again
/// when the controller is disposed, but only if this controller started it.
class PinController extends Notifier<PinState> {
  StreamSubscription<DbStats>? _statsSub;
  AudioLevelService? _audio;
  AppPaths? _paths;
  bool _startedAudio = false;

  /// Photo taken but not yet stored with a spot; deleted on dispose.
  String? _unsavedPhoto;

  @override
  PinState build() {
    final audio = ref.read(audioLevelServiceProvider);
    _audio = audio;
    _statsSub = audio.stats.listen(
      (stats) => state = state.copyWith(stats: stats),
      onError: (Object _) {},
    );
    ref.onDispose(_dispose);
    unawaited(_startAudio(audio));
    return const PinState();
  }

  Future<void> _startAudio(AudioLevelService audio) async {
    if (audio.isRunning) return;
    final result = await audio.start();
    if (!ref.mounted) {
      // Disposed while starting; make sure the microphone is released.
      if (result == AudioStartResult.started) unawaited(audio.stop());
      return;
    }
    switch (result) {
      case AudioStartResult.started:
        _startedAudio = true;
      case AudioStartResult.alreadyRunning:
        break;
      case AudioStartResult.permissionDenied:
        state = state.copyWith(error: () => PinError.microphoneDenied);
      case AudioStartResult.failed:
        state = state.copyWith(error: () => PinError.audioFailed);
    }
  }

  void _dispose() {
    unawaited(_statsSub?.cancel());
    if (_startedAudio) unawaited(_audio?.stop());
    final unsaved = _unsavedPhoto;
    if (unsaved != null) _deletePhoto(unsaved);
  }

  void selectTag(SpotTag? tag) {
    state = state.copyWith(tag: () => tag);
  }

  void clearError() {
    state = state.copyWith(error: () => null);
  }

  /// Opens the camera. A cancelled capture keeps the current photo.
  Future<void> capturePhoto() async {
    if (state.isCapturingPhoto || state.isSaving) return;
    state = state.copyWith(isCapturingPhoto: true, error: () => null);
    PinError? error;
    String? path;
    try {
      final paths = await ref.read(appPathsProvider.future);
      _paths = paths;
      final service = await ref.read(photoServiceProvider.future);
      path = await service.capture();
    } on CameraPermissionDeniedException {
      error = PinError.cameraDenied;
    } catch (_) {
      error = PinError.photoFailed;
    }
    if (!ref.mounted) {
      if (path != null) _deletePhoto(path);
      return;
    }
    final old = state.photoPath;
    if (path != null && old != null) _deletePhoto(old);
    if (path != null) _unsavedPhoto = path;
    state = state.copyWith(
      isCapturingPhoto: false,
      photoPath: path == null ? null : () => path,
      error: () => error,
    );
  }

  void removePhoto() {
    final old = state.photoPath;
    if (old == null) return;
    _deletePhoto(old);
    _unsavedPhoto = null;
    state = state.copyWith(photoPath: () => null);
  }

  /// Reads a GPS fix and stores a spot with the current level.
  ///
  /// Nothing is stored when the level is missing or the fix is less accurate
  /// than [ReadingGate.defaultMaxAccuracyM]; [PinState.error] says why.
  Future<void> save({String? notes}) async {
    if (!state.canSave) return;
    final stats = state.stats;
    if (stats == null) {
      state = state.copyWith(error: () => PinError.noReading);
      return;
    }
    state = state.copyWith(isSaving: true, error: () => null);

    final result = await ref.read(locationServiceProvider).currentPosition();
    if (!ref.mounted) return;
    final fix = result.fix;
    if (fix == null) {
      state = state.copyWith(
        isSaving: false,
        error: () => switch (result.failure) {
          LocationFailure.permissionDenied => PinError.locationPermissionDenied,
          LocationFailure.serviceDisabled => PinError.locationServiceDisabled,
          _ => PinError.locationUnavailable,
        },
      );
      return;
    }
    if (!const ReadingGate().accept(fix.accuracyMeters)) {
      state = state.copyWith(
        isSaving: false,
        error: () => PinError.poorAccuracy,
        accuracyMeters: fix.accuracyMeters,
      );
      return;
    }

    try {
      final repo = await ref.read(spotRepositoryProvider.future);
      final trimmed = notes?.trim();
      final tag = state.tag;
      final spot = await repo.create(
        Spot(
          title: tag?.label ?? defaultTitle,
          tag: tag,
          notes: trimmed == null || trimmed.isEmpty ? null : trimmed,
          latitude: fix.latitude,
          longitude: fix.longitude,
          // No heading service yet; stored as unknown.
          headingDeg: null,
          dbAvg: stats.leq,
          photoPath: state.photoPath,
          createdAt: DateTime.now(),
        ),
      );
      if (!ref.mounted) return;
      _unsavedPhoto = null;
      state = state.copyWith(isSaving: false, saved: spot);
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(isSaving: false, error: () => PinError.saveFailed);
    }
  }

  /// Title used when no tag is chosen.
  static const String defaultTitle = 'Pinned spot';

  void _deletePhoto(String relative) {
    final paths = _paths;
    if (paths == null) return;
    final file = File(paths.toAbsolute(relative));
    unawaited(
      file.delete().then<void>((_) {}).catchError((Object _) {
        // Best effort cleanup of an unsaved photo.
      }),
    );
  }
}

final pinControllerProvider =
    NotifierProvider.autoDispose<PinController, PinState>(PinController.new);
