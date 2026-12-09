import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/services/app_paths.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/aero_background.dart';
import '../../../core/theme/widgets/aero_button_grid.dart';
import '../../../core/theme/widgets/aero_faceplate.dart';
import '../../../core/theme/widgets/aero_hardware_key.dart';
import '../../../core/theme/widgets/aero_lcd_display.dart';
import '../../../core/theme/widgets/aero_toggle.dart';
import '../../../core/theme/widgets/aero_top_bar.dart';
import '../../../core/theme/widgets/glass_panel.dart';
import '../../map/domain/db_color_scale.dart';
import '../../sensing/data/audio_providers.dart';
import '../../sensing/domain/reading_gate.dart';
import '../domain/spot_tag.dart';
import 'pin_controller.dart';

/// Pins the current location with its sound level, a tag, notes and an
/// optional photo.
///
/// Obsidian Aero layout: hardware header, backdrop, LCD `NOW` and `LEQ` dB
/// readouts (LEQ is the saved value), tag toggle pills in a 2-column
/// [AeroButtonGrid] with the custom tag and notes in recessed wells, and a
/// full-width chrome-framed photo preview above a full-width capture key
/// (sharing the row equally with a remove key once a photo is taken), each on
/// a brushed gunmetal faceplate like the Walk deck, then a full-width
/// `SAVE SPOT` hardware key on its own faceplate (like the deck `START` key).
/// It stays inert until the first reading arrives and while saving. Wide
/// landscape boxes split into two scrolling columns, with the save key at the
/// bottom of the left one.
class QuickPinScreen extends ConsumerStatefulWidget {
  const QuickPinScreen({super.key});

  /// Key of the LCD `LEQ` readout (the value that is saved).
  static const Key levelKey = ValueKey('quickPin.level');

  /// Key of the LCD `NOW` readout (instant level, display only).
  static const Key nowKey = ValueKey('quickPin.now');

  /// Key of the chrome frame around the photo preview.
  static const Key photoFrameKey = ValueKey('quickPin.photoFrame');

  /// Key of the full-width `SAVE SPOT` hardware key.
  static const Key saveKey = ValueKey('quickPin.save');

  /// Key of the 2-column grid of preset tag pills.
  static const Key tagGridKey = ValueKey('quickPin.tagGrid');

  /// Key of the grid with the photo capture button (and the remove key once
  /// a photo is taken).
  static const Key photoGridKey = ValueKey('quickPin.photoGrid');

  /// Key of the `ADD PHOTO` / `RETAKE` hardware key.
  static const Key photoButtonKey = ValueKey('quickPin.photoButton');

  /// Key of the `REMOVE` photo hardware key.
  static const Key removePhotoKey = ValueKey('quickPin.removePhoto');

  @override
  ConsumerState<QuickPinScreen> createState() => _QuickPinScreenState();
}

class _QuickPinScreenState extends ConsumerState<QuickPinScreen> {
  final _notes = TextEditingController();
  final _customTag = TextEditingController();

  /// Narrowest box that gets the two-column landscape layout.
  static const double _twoColumnMinWidth = 560;

  @override
  void dispose() {
    _notes.dispose();
    _customTag.dispose();
    super.dispose();
  }

  void _leave() {
    final router = GoRouter.maybeOf(context);
    if (router == null) {
      Navigator.of(context).maybePop();
    } else if (router.canPop()) {
      router.pop();
    } else {
      router.go(AppRoutes.map);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(pinControllerProvider.select((s) => s.saved), (_, saved) {
      if (saved == null) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Spot saved')));
      _leave();
    });

    final state = ref.watch(pinControllerProvider);
    final controller = ref.read(pinControllerProvider.notifier);
    final paths = ref.watch(appPathsProvider).value;
    final live = state.stats != null;

    final level = _LevelReadout(state: state);
    final tags = _TagPanel(
      state: state,
      controller: controller,
      customTag: _customTag,
      notes: _notes,
    );
    final photo = _PhotoPanel(
      state: state,
      controller: controller,
      paths: paths,
    );
    final error = state.error == null ? null : _ErrorStrip(_message(state));
    final save = AeroFaceplate(
      child: AeroHardwareKey(
        key: QuickPinScreen.saveKey,
        icon: Icons.push_pin,
        label: state.isSaving ? 'SAVING' : 'SAVE SPOT',
        onPressed: state.canSave && live && !state.isCapturingPhoto
            ? () => controller.save(notes: _notes.text)
            : null,
      ),
    );

    return Scaffold(
      appBar: AeroTopBar(
        title: 'Quick pin',
        status: AeroStatusLed(
          label: live ? 'MIC LIVE' : 'MIC IDLE',
          active: live,
        ),
      ),
      body: AeroBackground(
        child: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide =
                  constraints.maxWidth > constraints.maxHeight &&
                  constraints.maxWidth >= _twoColumnMinWidth;
              if (!wide) {
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    level,
                    const SizedBox(height: 16),
                    tags,
                    const SizedBox(height: 16),
                    photo,
                    if (error != null) ...[const SizedBox(height: 16), error],
                    const SizedBox(height: 24),
                    save,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 2,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
                      children: [
                        level,
                        const SizedBox(height: 16),
                        photo,
                        if (error != null) ...[
                          const SizedBox(height: 16),
                          error,
                        ],
                        const SizedBox(height: 16),
                        save,
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(8, 16, 16, 16),
                      children: [tags],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  static String _message(PinState state) {
    switch (state.error!) {
      case PinError.microphoneDenied:
        return 'Microphone access is needed to measure sound. '
            'Allow it in settings.';
      case PinError.audioFailed:
        return 'Could not start the microphone.';
      case PinError.noReading:
        return 'Waiting for a sound reading. Try again in a moment.';
      case PinError.locationPermissionDenied:
        return 'Location access is needed to pin a spot. Allow it in settings.';
      case PinError.locationServiceDisabled:
        return 'Location is switched off. Turn it on, then retry.';
      case PinError.locationUnavailable:
        return 'Could not get your location. Retry.';
      case PinError.poorAccuracy:
        final accuracy = state.accuracyMeters;
        final shown = accuracy == null ? '' : ' (${accuracy.round()} m)';
        return 'GPS accuracy is too low$shown. It must be within '
            '${ReadingGate.defaultMaxAccuracyM.round()} m. '
            'Move to open sky and retry.';
      case PinError.cameraDenied:
        return 'Camera access is needed to add a photo. Allow it in settings.';
      case PinError.photoFailed:
        return 'Could not take the photo.';
      case PinError.saveFailed:
        return 'Could not save the spot. Retry.';
    }
  }
}

/// Faceplate with the LCD `NOW` and `LEQ` readouts and a hint that LEQ is
/// the saved value.
///
/// The glow of each follows its level band. The readouts share a row when
/// there is room ([sideBySideWidth]) and stack otherwise. Only this widget
/// watches the throttled instant level, so the rest of the screen does not
/// rebuild with it.
class _LevelReadout extends ConsumerWidget {
  const _LevelReadout({required this.state});

  final PinState state;

  /// Narrowest box that shows `NOW` and `LEQ` side by side.
  static const double sideBySideWidth = 240;

  static Color _glowFor(double db) => switch (DbColorScale.bandFor(db)) {
    DbBand.green => AsfColors.phosphorEmerald,
    DbBand.yellow || DbBand.orange => AsfColors.amberPeak,
    DbBand.red => AsfColors.crimsonPulse,
  };

  static Widget _lcd(Key key, String label, double? db) {
    final valid = db != null && db.isFinite;
    return AeroLcdDisplay(
      key: key,
      label: label,
      value: valid ? db.round().toString() : '--',
      unit: 'dB',
      glowColor: valid ? _glowFor(db) : AsfColors.textMuted,
      valueFontSize: 48,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = _lcd(
      QuickPinScreen.nowKey,
      'NOW',
      ref.watch(liveNowDbProvider).value,
    );
    final leq = _lcd(QuickPinScreen.levelKey, 'LEQ', state.stats?.leq);
    return AeroFaceplate(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= sideBySideWidth) {
                return Row(
                  children: [
                    Expanded(child: now),
                    const SizedBox(width: 8),
                    Expanded(child: leq),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [now, const SizedBox(height: 8), leq],
              );
            },
          ),
          const SizedBox(height: 6),
          Text(
            'Saved value: LEQ (4 s average)',
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AsfColors.textMuted,
              shadows: AsfShadows.text,
            ),
          ),
        ],
      ),
    );
  }
}

/// Uppercase muted caption above a group of controls.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: AsfColors.textMuted,
        letterSpacing: 1.2,
        shadows: AsfShadows.text,
      ),
    );
  }
}

/// Faceplate with the preset tag pills (2 equal columns, the odd last pill
/// spanning the full width), the custom tag and the notes.
class _TagPanel extends StatelessWidget {
  const _TagPanel({
    required this.state,
    required this.controller,
    required this.customTag,
    required this.notes,
  });

  final PinState state;
  final PinController controller;
  final TextEditingController customTag;
  final TextEditingController notes;

  @override
  Widget build(BuildContext context) {
    return AeroFaceplate(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionLabel('TAG'),
          const SizedBox(height: 8),
          AeroButtonGrid(
            key: QuickPinScreen.tagGridKey,
            rows: AeroButtonGrid.chunk([
              for (final tag in SpotTag.presets)
                AeroToggle(
                  label: tag.label,
                  value: state.tag == tag,
                  onChanged: (selected) {
                    customTag.clear();
                    controller.selectTag(selected ? tag : null);
                  },
                ),
            ]),
          ),
          const SizedBox(height: 12),
          _RecessedField(
            controller: customTag,
            label: 'Custom tag',
            hint: SpotTag.suggestedLabels.first,
            onChanged: (text) => controller.selectTag(SpotTag.parse(text)),
          ),
          const SizedBox(height: 8),
          _RecessedField(
            controller: notes,
            label: 'Notes',
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
          ),
        ],
      ),
    );
  }
}

/// Faceplate with the optional photo: a full-width chrome-framed preview once
/// taken, then a grid row with the capture hardware key across the full
/// width, split into 2 equal cells with the remove key when a photo exists.
class _PhotoPanel extends StatelessWidget {
  const _PhotoPanel({
    required this.state,
    required this.controller,
    required this.paths,
  });

  final PinState state;
  final PinController controller;
  final AppPaths? paths;

  @override
  Widget build(BuildContext context) {
    final photoPath = state.photoPath;
    final hasPhoto = photoPath != null;
    final busy = state.isCapturingPhoto || state.isSaving;
    return AeroFaceplate(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionLabel('PHOTO'),
          const SizedBox(height: 8),
          if (hasPhoto) ...[
            _ChromeThumbnail(
              file: paths == null ? null : File(paths!.toAbsolute(photoPath)),
            ),
            const SizedBox(height: 12),
          ],
          AeroButtonGrid(
            key: QuickPinScreen.photoGridKey,
            rows: [
              [
                AeroHardwareKey(
                  key: QuickPinScreen.photoButtonKey,
                  icon: Icons.photo_camera,
                  label: hasPhoto ? 'RETAKE' : 'ADD PHOTO',
                  onPressed: busy ? null : controller.capturePhoto,
                ),
                if (hasPhoto)
                  Tooltip(
                    message: 'Remove photo',
                    child: AeroHardwareKey(
                      key: QuickPinScreen.removePhotoKey,
                      icon: Icons.close,
                      label: 'REMOVE',
                      onPressed: state.isSaving ? null : controller.removePhoto,
                    ),
                  ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Text field set into a recessed dark well (the LCD well fill) so its label,
/// hint and text read clearly on the brushed faceplate.
class _RecessedField extends StatelessWidget {
  const _RecessedField({
    required this.controller,
    required this.label,
    this.hint,
    this.onChanged,
    this.minLines,
    this.maxLines = 1,
    this.textCapitalization = TextCapitalization.none,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final int? minLines;
  final int? maxLines;
  final TextCapitalization textCapitalization;

  static const BorderRadius _radius = BorderRadius.all(Radius.circular(10));

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AsfGradients.vfdWell,
        borderRadius: _radius,
        border: Border.all(color: AsfColors.chromeDark),
      ),
      child: ClipRRect(
        borderRadius: _radius,
        child: TextField(
          controller: controller,
          onChanged: onChanged,
          minLines: minLines,
          maxLines: maxLines,
          textCapitalization: textCapitalization,
          cursorColor: AsfColors.crimsonPulse,
          style: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(color: AsfColors.textPrimary),
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            labelStyle: const TextStyle(color: AsfColors.textMuted),
            floatingLabelStyle: const TextStyle(color: AsfColors.textMuted),
            hintStyle: TextStyle(
              color: AsfColors.textMuted.withValues(alpha: 0.6),
            ),
            filled: false,
            contentPadding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: AsfColors.crimsonPulse, width: 2),
            ),
          ),
        ),
      ),
    );
  }
}

/// Photo preview inside a liquid-chrome bezel, spanning the full available
/// width with a height that follows the photo's own aspect ratio.
///
/// A camera-icon placeholder at [_placeholderAspectRatio] keeps the layout
/// from collapsing while the app paths load, before the image has decoded
/// and when decoding fails. The image is decoded at the displayed width times
/// the device pixel ratio so it stays sharp without wasting memory.
class _ChromeThumbnail extends StatelessWidget {
  const _ChromeThumbnail({required this.file});

  /// Photo file, or null while the app paths are still loading.
  final File? file;

  static const double _bezel = 3;
  static const double _placeholderAspectRatio = 4 / 3;

  @override
  Widget build(BuildContext context) {
    const placeholder = AspectRatio(
      aspectRatio: _placeholderAspectRatio,
      child: ColoredBox(
        color: AsfColors.obsidianVoid,
        child: Center(
          child: Icon(Icons.photo_camera, color: AsfColors.textMuted),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final imageWidth = width - 2 * _bezel;
        final pixelRatio = MediaQuery.devicePixelRatioOf(context);
        final cacheWidth = (imageWidth * pixelRatio).round();
        final photo = file;
        return Semantics(
          image: true,
          label: 'Photo attached',
          child: SizedBox(
            width: width,
            child: DecoratedBox(
              key: QuickPinScreen.photoFrameKey,
              decoration: BoxDecoration(
                gradient: AsfGradients.liquidChrome,
                borderRadius: const BorderRadius.all(Radius.circular(12)),
                border: Border.all(color: AsfColors.chromeLight),
                boxShadow: AsfShadows.depth,
              ),
              child: Padding(
                padding: const EdgeInsets.all(_bezel),
                child: ClipRRect(
                  borderRadius: const BorderRadius.all(Radius.circular(9)),
                  child: photo == null || cacheWidth <= 0
                      ? placeholder
                      : Image.file(
                          photo,
                          width: imageWidth,
                          fit: BoxFit.fitWidth,
                          cacheWidth: cacheWidth,
                          excludeFromSemantics: true,
                          frameBuilder: (_, child, frame, syncLoaded) =>
                              frame == null && !syncLoaded
                              ? placeholder
                              : child,
                          errorBuilder: (_, _, _) => placeholder,
                        ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Smoked-glass strip with the current error message.
class _ErrorStrip extends StatelessWidget {
  const _ErrorStrip(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      borderRadius: const BorderRadius.all(Radius.circular(14)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: AsfColors.crimsonPulse),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              key: const Key('pin-error'),
              style: const TextStyle(
                color: AsfColors.textPrimary,
                shadows: AsfShadows.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
