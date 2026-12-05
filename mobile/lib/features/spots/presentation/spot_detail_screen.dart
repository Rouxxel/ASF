import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/services/app_paths.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/gel_button.dart';
import '../../../core/theme/widgets/glass_panel.dart';
import '../../../core/theme/widgets/led_readout.dart';
import '../../map/domain/db_color_scale.dart';
import '../data/spot_providers.dart';
import '../domain/spot.dart';
import '../domain/spot_tag.dart';

/// Shows one saved spot with edit and delete actions.
class SpotDetailScreen extends ConsumerWidget {
  const SpotDetailScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spotId = int.tryParse(id);
    if (spotId == null) return const _NotFound();
    final spot = ref.watch(spotByIdProvider(spotId));
    return spot.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Spot')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Spot')),
        body: const Center(child: Text('Could not load this spot.')),
      ),
      data: (data) => data == null
          ? const _NotFound()
          : _SpotDetailView(spot: data, spotId: spotId),
    );
  }
}

class _NotFound extends StatelessWidget {
  const _NotFound();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Spot')),
      body: const Center(child: Text('Spot not found')),
    );
  }
}

class _SpotDetailView extends ConsumerWidget {
  const _SpotDetailView({required this.spot, required this.spotId});

  final Spot spot;
  final int spotId;

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _formatTime(DateTime t) =>
      '${t.year}-${_two(t.month)}-${_two(t.day)} '
      '${_two(t.hour)}:${_two(t.minute)}';

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final edited = await showDialog<Spot>(
      context: context,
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
      builder: (ctx) => AlertDialog(
        title: const Text('Delete spot?'),
        content: const Text('This also removes its photo and 3D scan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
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
    final notes = spot.notes?.trim() ?? '';
    final tag = spot.tag;

    return Scaffold(
      appBar: AppBar(
        title: Text(spot.title),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit),
            onPressed: () => _edit(context, ref),
          ),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete),
            onPressed: () => _delete(context, ref),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (photoPath != null && paths != null) ...[
            ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(20)),
              child: Image.file(
                File(paths.toAbsolute(photoPath)),
                height: 220,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox(
                  height: 220,
                  child: Center(child: Text('Photo unavailable')),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(spot.title, style: Theme.of(context).textTheme.titleLarge),
                if (tag != null) ...[
                  const SizedBox(height: 8),
                  Chip(label: Text(tag.label)),
                ],
                const SizedBox(height: 12),
                Text(
                  _formatTime(spot.createdAt),
                  style: const TextStyle(color: AsfColors.silver),
                ),
                if (notes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(notes),
                ],
              ],
            ),
          ),
          if (dbAvg != null) ...[
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: LedReadout(
                label: 'AVG NOISE',
                value: '${dbAvg.toStringAsFixed(1)} dB',
                color: DbColorScale.colorFor(dbAvg),
              ),
            ),
          ],
          if (spot.glbPath != null) ...[
            const SizedBox(height: 24),
            Align(
              alignment: Alignment.centerLeft,
              child: GelButton(
                onPressed: () => context.push(AppRoutes.viewerFor('$spotId')),
                child: const Text('View 3D'),
              ),
            ),
          ],
        ],
      ),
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
    return AlertDialog(
      title: const Text('Edit spot'),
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
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
