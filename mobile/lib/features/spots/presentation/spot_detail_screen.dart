import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/services/app_paths.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/aero_background.dart';
import '../../../core/theme/widgets/aero_lcd_display.dart';
import '../../../core/theme/widgets/aero_top_bar.dart';
import '../../../core/theme/widgets/gel_button.dart';
import '../../../core/theme/widgets/glass_panel.dart';
import '../../map/domain/db_color_scale.dart';
import '../data/spot_providers.dart';
import '../domain/spot.dart';
import '../domain/spot_tag.dart';

/// Shows one saved spot with edit and delete actions.
class SpotDetailScreen extends ConsumerWidget {
  const SpotDetailScreen({super.key, required this.id});

  final String id;

  /// Key of the Edit gel button.
  static const Key editKey = ValueKey('spotDetail.edit');

  /// Key of the Delete gel button.
  static const Key deleteKey = ValueKey('spotDetail.delete');

  /// Key of the View 3D gel button.
  static const Key view3dKey = ValueKey('spotDetail.view3d');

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
    final dbAvg = spot.dbAvg;

    final photo = photoPath != null && paths != null
        ? _ChromePhotoFrame(file: File(paths.toAbsolute(photoPath)))
        : null;
    final lcd = dbAvg == null
        ? null
        : Align(
            alignment: AlignmentDirectional.centerStart,
            child: AeroLcdDisplay(
              label: 'AVG NOISE',
              value: dbAvg.toStringAsFixed(1),
              unit: 'dB',
              glowColor: DbColorScale.colorFor(dbAvg),
            ),
          );
    final card = _DetailCard(spot: spot, time: _formatTime(spot.createdAt));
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
                  card,
                  if (lcd != null) ...[const SizedBox(height: _gap), lcd],
                  const SizedBox(height: _gap + 8),
                  actions,
                ],
              ),
            );
          }
          final left = [
            ?photo,
            if (photo != null && lcd != null) const SizedBox(height: _gap),
            ?lcd,
          ];
          return SingleChildScrollView(
            padding: const EdgeInsets.all(_gap),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (left.isNotEmpty) ...[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: left,
                    ),
                  ),
                  const SizedBox(width: _gap),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      card,
                      const SizedBox(height: _gap),
                      actions,
                    ],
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

/// Glass card with the title, tag, time and notes.
class _DetailCard extends StatelessWidget {
  const _DetailCard({required this.spot, required this.time});

  final Spot spot;
  final String time;

  @override
  Widget build(BuildContext context) {
    final notes = spot.notes?.trim() ?? '';
    final tag = spot.tag;
    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            spot.title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: AsfColors.textPrimary,
              shadows: AsfShadows.text,
            ),
          ),
          if (tag != null) ...[
            const SizedBox(height: 8),
            Chip(
              label: Text(
                tag.label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            time,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: AsfColors.textMuted,
              shadows: AsfShadows.text,
            ),
          ),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              notes,
              style: const TextStyle(
                color: AsfColors.textPrimary,
                shadows: AsfShadows.text,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Spot photo inside a liquid-chrome bezel.
class _ChromePhotoFrame extends StatelessWidget {
  const _ChromePhotoFrame({required this.file});

  final File file;

  static const double _height = 220;
  static const _outerRadius = BorderRadius.all(Radius.circular(20));
  static const _innerRadius = BorderRadius.all(Radius.circular(16));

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
        padding: const EdgeInsets.all(4),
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

/// Gel buttons for View 3D (only with a scan), Edit and Delete.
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
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        if (onView3d != null)
          GelButton(
            key: SpotDetailScreen.view3dKey,
            onPressed: onView3d,
            child: const _ButtonLabel(icon: Icons.view_in_ar, text: 'View 3D'),
          ),
        GelButton(
          key: SpotDetailScreen.editKey,
          onPressed: onEdit,
          child: const _ButtonLabel(icon: Icons.edit, text: 'Edit'),
        ),
        GelButton(
          key: SpotDetailScreen.deleteKey,
          onPressed: onDelete,
          child: const _ButtonLabel(icon: Icons.delete, text: 'Delete'),
        ),
      ],
    );
  }
}

class _ButtonLabel extends StatelessWidget {
  const _ButtonLabel({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 8),
        Text(
          text,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
        ),
      ],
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
