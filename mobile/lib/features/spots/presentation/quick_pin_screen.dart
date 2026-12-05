import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/gel_button.dart';
import '../../../core/theme/widgets/glass_panel.dart';
import '../../../core/theme/widgets/led_readout.dart';
import '../../map/domain/db_color_scale.dart';
import '../../sensing/domain/reading_gate.dart';
import '../domain/spot_tag.dart';
import 'pin_controller.dart';

/// Pins the current location with its sound level, a tag, notes and an
/// optional photo.
class QuickPinScreen extends ConsumerStatefulWidget {
  const QuickPinScreen({super.key});

  @override
  ConsumerState<QuickPinScreen> createState() => _QuickPinScreenState();
}

class _QuickPinScreenState extends ConsumerState<QuickPinScreen> {
  final _notes = TextEditingController();
  final _customTag = TextEditingController();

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
    final stats = state.stats;

    return Scaffold(
      appBar: AppBar(title: const Text('Quick pin')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            LedReadout(
              label: 'LEQ dB',
              value: stats == null ? '--' : stats.leq.round().toString(),
              color: stats == null
                  ? AsfColors.silver
                  : DbColorScale.colorFor(stats.leq),
              fontSize: 48,
            ),
            const SizedBox(height: 16),
            GlassPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Tag'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tag in SpotTag.presets)
                        ChoiceChip(
                          label: Text(tag.label),
                          selected: state.tag == tag,
                          onSelected: (selected) {
                            _customTag.clear();
                            controller.selectTag(selected ? tag : null);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _customTag,
                    decoration: InputDecoration(
                      labelText: 'Custom tag',
                      hintText: SpotTag.suggestedLabels.first,
                    ),
                    onChanged: (text) =>
                        controller.selectTag(SpotTag.parse(text)),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _notes,
                    decoration: const InputDecoration(labelText: 'Notes'),
                    minLines: 2,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _PhotoRow(state: state, controller: controller),
            if (state.error != null) ...[
              const SizedBox(height: 16),
              Text(
                _message(state),
                key: const Key('pin-error'),
                style: const TextStyle(color: AsfColors.accent),
              ),
            ],
            const SizedBox(height: 24),
            Center(
              child: GelButton(
                onPressed: state.canSave && !state.isCapturingPhoto
                    ? () => controller.save(notes: _notes.text)
                    : null,
                child: Text(state.isSaving ? 'Saving...' : 'Save spot'),
              ),
            ),
          ],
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

class _PhotoRow extends StatelessWidget {
  const _PhotoRow({required this.state, required this.controller});

  final PinState state;
  final PinController controller;

  @override
  Widget build(BuildContext context) {
    final hasPhoto = state.photoPath != null;
    return Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        GelButton(
          onPressed: state.isCapturingPhoto || state.isSaving
              ? null
              : controller.capturePhoto,
          child: Text(hasPhoto ? 'Retake photo' : 'Add photo (optional)'),
        ),
        if (hasPhoto) ...[
          const Text('Photo attached'),
          IconButton(
            tooltip: 'Remove photo',
            onPressed: state.isSaving ? null : controller.removePhoto,
            icon: const Icon(Icons.close),
          ),
        ],
      ],
    );
  }
}
