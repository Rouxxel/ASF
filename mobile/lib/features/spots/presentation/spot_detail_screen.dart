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
import '../../../core/theme/widgets/aero_top_bar.dart';
import '../../../core/theme/widgets/gel_button.dart';
import '../../../core/theme/widgets/glass_panel.dart';
import '../../map/domain/db_color_scale.dart';
import '../data/spot_providers.dart';
import '../domain/spot.dart';
import '../domain/spot_tag.dart';

/// Shows one saved spot with edit and delete actions.
///
/// Every element sits on a brushed gunmetal [AeroFaceplate] like the Walk
/// deck: the photo (when there is one), the details with the full-width
/// `AVG NOISE` LCD, and the `VIEW 3D` / `EDIT` / `DELETE` hardware keys.
class SpotDetailScreen extends ConsumerWidget {
  const SpotDetailScreen({super.key, required this.id});

  final String id;

  /// Key of the `EDIT` hardware key.
  static const Key editKey = ValueKey('spotDetail.edit');

  /// Key of the `DELETE` hardware key.
  static const Key deleteKey = ValueKey('spotDetail.delete');

  /// Key of the `VIEW 3D` hardware key.
  static const Key view3dKey = ValueKey('spotDetail.view3d');

  /// Key of the faceplate holding the photo.
  static const Key photoFaceplateKey = ValueKey('spotDetail.photoFaceplate');

  /// Key of the faceplate with the title, tag, time, notes and LCD.
  static const Key detailsFaceplateKey = ValueKey(
    'spotDetail.detailsFaceplate',
  );

  /// Key of the faceplate with the hardware keys.
  static const Key actionsFaceplateKey = ValueKey(
    'spotDetail.actionsFaceplate',
  );

  /// Key of the `AVG NOISE` LCD.
  static const Key avgNoiseKey = ValueKey('spotDetail.avgNoise');

  /// Key of the uppercase tag label.
  static const Key tagLabelKey = ValueKey('spotDetail.tagLabel');

  /// Key of the recessed notes well.
  static const Key notesWellKey = ValueKey('spotDetail.notesWell');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spotId = int.tryParse(id);
    if (spotId == null) return const _NotFound();
    final spot = ref.watch(spotByIdProvider(spotId));
    return spot.when(
      loading: () => const _Shell(
        title: 'Spot',
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => const _Shell(
        title: 'Spot',
        child: _Message('Could not load this spot.'),
      ),
      data: (data) => data == null
          ? const _NotFound()
          : _SpotDetailView(spot: data, spotId: spotId),
    );
  }
}

/// Header bar over the Aero background, shared by every state.
class _Shell extends StatelessWidget {
  const _Shell({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AsfColors.obsidianVoid,
      appBar: AeroTopBar(title: title),
      body: AeroBackground(child: SafeArea(top: false, child: child)),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: GlassPanel(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AsfColors.textPrimary,
              shadows: AsfShadows.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _NotFound extends StatelessWidget {
  const _NotFound();

  @override
  Widget build(BuildContext context) {
    return const _Shell(title: 'Spot', child: _Message('Spot not found'));
  }
}

class _SpotDetailView extends ConsumerWidget {
  const _SpotDetailView({required this.spot, required this.spotId});

  final Spot spot;
  final int spotId;

  /// Widths at or above this, in landscape, use the two-column layout.
  static const double _wideBreakpoint = 560;
  static const double _gap = 16;

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _formatTime(DateTime t) =>
      '${t.year}-${_two(t.month)}-${_two(t.day)} '
      '${_two(t.hour)}:${_two(t.minute)}';

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final edited = await showDialog<Spot>(
      context: context,
      barrierColor: AsfColors.scrim,
      builder: (_) => _EditDialog(spot: spot),
    );
    if (edited == null) return;
    final repo = await ref.read(spotRepositoryProvider.future);
    await repo.update(edited);
    ref.invalidate(spotByIdProvider(spotId));
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: AsfColors.scrim,
      builder: (ctx) => _AeroDialog(
        title: 'Delete spot?',
        content: const Text('This also removes its photo and 3D scan.'),
        cancel: () => Navigator.of(ctx).pop(false),
        confirmLabel: 'Delete',
        confirm: () => Navigator.of(ctx).pop(true),
      ),
    );
    if (confirmed != true) return;
    final repo = await ref.read(spotRepositoryProvider.future);
    await repo.delete(spotId);
    ref.invalidate(spotByIdProvider(spotId));
    if (!context.mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.map);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final paths = ref.watch(appPathsProvider).asData?.value;
    final photoPath = spot.photoPath;

    final photo = photoPath != null && paths != null
        ? AeroFaceplate(
            key: SpotDetailScreen.photoFaceplateKey,
            child: _ChromePhotoFrame(file: File(paths.toAbsolute(photoPath))),
          )
        : null;
    final details = _DetailCard(spot: spot, time: _formatTime(spot.createdAt));
    final actions = _Actions(
      onView3d: spot.glbPath == null
          ? null
          : () => context.push(AppRoutes.viewerFor('$spotId')),
      onEdit: () => _edit(context, ref),
      onDelete: () => _delete(context, ref),
    );

    return _Shell(
      title: spot.title,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide =
              constraints.maxWidth > constraints.maxHeight &&
              constraints.maxWidth >= _wideBreakpoint;
          if (!wide) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(_gap),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (photo != null) ...[photo, const SizedBox(height: _gap)],
                  details,
                  const SizedBox(height: _gap),
                  actions,
                ],
              ),
            );
          }
          // With a photo: photo on the left, details and actions on the
          // right. Without: details on the left, actions on the right.
          final left = photo ?? details;
          final right = [
            if (photo != null) ...[details, const SizedBox(height: _gap)],
            actions,
          ];
          return SingleChildScrollView(
            padding: const EdgeInsets.all(_gap),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: left),
                const SizedBox(width: _gap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: right,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Faceplate with the title, the tag (only when it differs from the title),
/// the time, the notes in a recessed well and the full-width `AVG NOISE` LCD.
class _DetailCard extends StatelessWidget {
  const _DetailCard({required this.spot, required this.time});

  final Spot spot;
  final String time;

  /// Whether [tag] adds information beyond [title] (case-insensitive,
  /// trimmed comparison).
  static bool showsTag(String title, SpotTag? tag) =>
      tag != null &&
      tag.label.trim().toLowerCase() != title.trim().toLowerCase();

  @override
  Widget build(BuildContext context) {
    final notes = spot.notes?.trim() ?? '';
    final tag = spot.tag;
    final dbAvg = spot.dbAvg;
    return AeroFaceplate(
      key: SpotDetailScreen.detailsFaceplateKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            spot.title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: AsfColors.textPrimary,
              shadows: AsfShadows.text,
            ),
          ),
          if (showsTag(spot.title, tag)) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _TagLabel(tag!.label),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            time,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: AsfColors.textMuted,
              shadows: AsfShadows.text,
            ),
          ),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 12),
            _NotesWell(notes),
          ],
          if (dbAvg != null) ...[
            const SizedBox(height: 12),
            AeroLcdDisplay(
              key: SpotDetailScreen.avgNoiseKey,
              label: 'AVG NOISE',
              value: dbAvg.toStringAsFixed(1),
              unit: 'dB',
              glowColor: DbColorScale.colorFor(dbAvg),
            ),
          ],
        ],
      ),
    );
  }
}

/// Small uppercase tag label in a recessed well with a lit LED dot.
class _TagLabel extends StatelessWidget {
  const _TagLabel(this.label);

  final String label;

  static const BorderRadius _radius = BorderRadius.all(Radius.circular(6));

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      key: SpotDetailScreen.tagLabelKey,
      decoration: BoxDecoration(
        gradient: AsfGradients.vfdWell,
        borderRadius: _radius,
        border: Border.all(color: AsfColors.chromeDark),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  color: AsfColors.crimsonPulse,
                  shape: BoxShape.circle,
                ),
                child: SizedBox.square(dimension: 6),
              ),
              const SizedBox(width: 6),
              Text(
                label.toUpperCase(),
                maxLines: 1,
                softWrap: false,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AsfColors.textPrimary,
                  letterSpacing: 1.2,
                  shadows: AsfShadows.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Read-only notes set into a recessed dark well (the LCD well fill), like
/// the Quick pin notes field.
class _NotesWell extends StatelessWidget {
  const _NotesWell(this.notes);

  final String notes;

  static const BorderRadius _radius = BorderRadius.all(Radius.circular(10));

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      key: SpotDetailScreen.notesWellKey,
      decoration: BoxDecoration(
        gradient: AsfGradients.vfdWell,
        borderRadius: _radius,
        border: Border.all(color: AsfColors.chromeDark),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Text(
          notes,
          style: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(color: AsfColors.textPrimary),
        ),
      ),
    );
  }
}

/// Spot photo inside a liquid-chrome bezel.
class _ChromePhotoFrame extends StatelessWidget {
  const _ChromePhotoFrame({required this.file});

  final File file;

  static const double _height = 220;
  static const _outerRadius = BorderRadius.all(Radius.circular(12));
  static const _innerRadius = BorderRadius.all(Radius.circular(9));

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AsfGradients.liquidChrome,
        borderRadius: _outerRadius,
        border: Border.all(color: AsfColors.chromeLight),
        boxShadow: AsfShadows.depth,
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: ClipRRect(
          borderRadius: _innerRadius,
          child: ColoredBox(
            color: AsfColors.obsidianVoid,
            child: Image.file(
              file,
              height: _height,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox(
                height: _height,
                child: Center(
                  child: Text(
                    'Photo unavailable',
                    style: TextStyle(color: AsfColors.textMuted),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Faceplate with hardware keys like the Walk deck: `VIEW 3D` (only with a
/// scan) across the full width, then `EDIT` and `DELETE` as equal cells.
class _Actions extends StatelessWidget {
  const _Actions({
    required this.onView3d,
    required this.onEdit,
    required this.onDelete,
  });

  final VoidCallback? onView3d;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final view3d = onView3d;
    return AeroFaceplate(
      key: SpotDetailScreen.actionsFaceplateKey,
      child: AeroButtonGrid(
        rows: [
          if (view3d != null)
            [
              AeroHardwareKey(
                key: SpotDetailScreen.view3dKey,
                icon: Icons.view_in_ar,
                label: 'VIEW 3D',
                onPressed: view3d,
              ),
            ],
          [
            AeroHardwareKey(
              key: SpotDetailScreen.editKey,
              icon: Icons.edit,
              label: 'EDIT',
              onPressed: onEdit,
            ),
            AeroHardwareKey(
              key: SpotDetailScreen.deleteKey,
              icon: Icons.delete,
              label: 'DELETE',
              onPressed: onDelete,
            ),
          ],
        ],
      ),
    );
  }
}

/// Smoked-glass dialog with a muted Cancel key and a gel confirm button.
///
/// The glass surface, rim and type come from the theme's dialog defaults.
class _AeroDialog extends StatelessWidget {
  const _AeroDialog({
    required this.title,
    required this.content,
    required this.cancel,
    required this.confirmLabel,
    required this.confirm,
  });

  final String title;
  final Widget content;
  final VoidCallback cancel;
  final String confirmLabel;
  final VoidCallback confirm;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(title),
      content: content,
      actionsAlignment: MainAxisAlignment.end,
      actions: [
        TextButton(
          onPressed: cancel,
          style: TextButton.styleFrom(foregroundColor: AsfColors.textMuted),
          child: const Text('Cancel', maxLines: 1, softWrap: false),
        ),
        GelButton(
          onPressed: confirm,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: Text(confirmLabel, maxLines: 1, softWrap: false),
        ),
      ],
    );
  }
}

class _EditDialog extends StatefulWidget {
  const _EditDialog({required this.spot});

  final Spot spot;

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final TextEditingController _title = TextEditingController(
    text: widget.spot.title,
  );
  late final TextEditingController _tag = TextEditingController(
    text: widget.spot.tag?.label ?? '',
  );
  late final TextEditingController _notes = TextEditingController(
    text: widget.spot.notes ?? '',
  );

  @override
  void dispose() {
    _title.dispose();
    _tag.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final notes = _notes.text.trim();
    final s = widget.spot;
    Navigator.of(context).pop(
      Spot(
        id: s.id,
        title: title,
        tag: SpotTag.parse(_tag.text),
        notes: notes.isEmpty ? null : notes,
        latitude: s.latitude,
        longitude: s.longitude,
        headingDeg: s.headingDeg,
        dbAvg: s.dbAvg,
        photoPath: s.photoPath,
        glbPath: s.glbPath,
        glbSizeBytes: s.glbSizeBytes,
        createdAt: s.createdAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _AeroDialog(
      title: 'Edit spot',
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            TextField(
              controller: _tag,
              decoration: const InputDecoration(labelText: 'Tag'),
            ),
            TextField(
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Notes'),
              maxLines: 3,
            ),
          ],
        ),
      ),
      cancel: () => Navigator.of(context).pop(),
      confirmLabel: 'Save',
      confirm: _save,
    );
  }
}
