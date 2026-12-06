import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/services/app_paths.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/glass_panel.dart';
import '../../settings/data/settings_repository.dart';
import '../../spots/data/spot_providers.dart';
import '../../spots/domain/spot.dart';
import '../data/storage_usage.dart';

/// Formats [bytes] as a short human-readable size (e.g. `12.4 MB`).
String formatBytes(int bytes) {
  if (bytes >= bytesPerGb) {
    return '${(bytes / bytesPerGb).toStringAsFixed(2)} GB';
  }
  if (bytes >= bytesPerMb) {
    return '${(bytes / bytesPerMb).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '$bytes B';
}

/// Deletes the `.glb` file of spot [spotId] and clears its `glb_path` and
/// `glb_size_bytes`. The spot itself and its photo are kept.
Future<void> deleteScan(WidgetRef ref, int spotId) async {
  final repo = await ref.read(spotRepositoryProvider.future);
  final paths = await ref.read(appPathsProvider.future);
  final spot = await repo.getById(spotId);
  if (spot == null) return;
  final glb = spot.glbPath;
  if (glb != null) {
    final file = File(paths.toAbsolute(glb));
    if (await file.exists()) await file.delete();
  }
  await repo.update(
    Spot(
      id: spot.id,
      title: spot.title,
      tag: spot.tag,
      notes: spot.notes,
      latitude: spot.latitude,
      longitude: spot.longitude,
      headingDeg: spot.headingDeg,
      dbAvg: spot.dbAvg,
      photoPath: spot.photoPath,
      createdAt: spot.createdAt,
    ),
  );
}

/// Shows storage used by scans, photos, walk data and the map tile cache
/// against the user's threshold and
/// lets the user delete individual scans.
class StorageScreen extends ConsumerWidget {
  const StorageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usage = ref.watch(storageUsageProvider);
    final threshold =
        ref.watch(storageThresholdBytesProvider).value ??
        defaultStorageThresholdBytes;
    return Scaffold(
      appBar: AppBar(title: const Text('Storage')),
      body: usage.when(
        loading: () => const Center(child: Text('Measuring storage...')),
        error: (e, _) => Center(child: Text('Could not read storage: $e')),
        data: (data) => _Body(usage: data, threshold: threshold),
      ),
    );
  }
}

String _plural(int count, String noun) =>
    '$count ${count == 1 ? noun : '${noun}s'}';

/// One labelled size line of the storage breakdown.
class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    super.key,
    required this.label,
    required this.bytes,
    this.detail,
    this.emphasize = false,
  });

  final String label;
  final int bytes;
  final String? detail;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: emphasize ? null : AsfColors.silver,
      fontWeight: emphasize ? FontWeight.w600 : null,
    );
    final extra = detail;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: style),
                if (extra != null)
                  Text(
                    extra,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: AsfColors.silver),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(formatBytes(bytes), style: style),
        ],
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.usage, required this.threshold});

  final StorageUsage usage;
  final int threshold;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final exceeded = usage.totalBytes > threshold;
    final scans = usage.spots.where((s) => s.glbBytes > 0).toList()
      ..sort((a, b) => b.glbBytes.compareTo(a.glbBytes));
    final color = exceeded ? AsfColors.accent : AsfColors.extra;
    final fraction = threshold <= 0
        ? 1.0
        : (usage.totalBytes / threshold).clamp(0.0, 1.0);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${formatBytes(usage.totalBytes)} of ${formatBytes(threshold)}',
                key: const Key('storage_total'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: fraction,
                  minHeight: 8,
                  color: color,
                  backgroundColor: AsfColors.chrome,
                ),
              ),
              const SizedBox(height: 12),
              _BreakdownRow(
                key: const Key('storage_scans'),
                label: '3D scans',
                bytes: usage.glbBytes,
              ),
              _BreakdownRow(
                key: const Key('storage_photos'),
                label: 'Photos',
                bytes: usage.photoBytes,
              ),
              _BreakdownRow(
                key: const Key('storage_walk_data'),
                label: 'Walk data (sound levels and GPS)',
                detail:
                    '${_plural(usage.walkCount, 'walk')} Â· '
                    '${_plural(usage.readingCount, 'reading')}',
                bytes: usage.walkDataBytes,
              ),
              _BreakdownRow(
                key: const Key('storage_tile_cache'),
                label: 'Map tile cache',
                bytes: usage.tileCacheBytes,
              ),
              const Divider(color: AsfColors.chrome),
              _BreakdownRow(
                key: const Key('storage_breakdown_total'),
                label: 'Total',
                bytes: usage.totalBytes,
                emphasize: true,
              ),
              if (exceeded) ...[
                const SizedBox(height: 12),
                const Row(
                  key: Key('storage_warning'),
                  children: [
                    Icon(Icons.warning_amber, color: AsfColors.accent),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Storage limit exceeded. Delete scans to free space.',
                        style: TextStyle(color: AsfColors.accent),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (scans.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: Text(
                'No scans stored.',
                style: TextStyle(color: AsfColors.silver),
              ),
            ),
          )
        else
          for (final scan in scans)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassPanel(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(scan.title),
                  subtitle: Text(
                    formatBytes(scan.glbBytes),
                    style: const TextStyle(color: AsfColors.silver),
                  ),
                  trailing: IconButton(
                    key: Key('delete_scan_${scan.spotId}'),
                    tooltip: 'Delete scan',
                    icon: const Icon(Icons.delete_outline),
                    color: AsfColors.accent,
                    onPressed: () => _confirmDelete(context, ref, scan),
                  ),
                ),
              ),
            ),
      ],
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    SpotStorageUsage scan,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete scan?'),
        content: Text(
          'The 3D scan of "${scan.title}" (${formatBytes(scan.glbBytes)}) '
          'will be removed. The spot is kept.',
        ),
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
    if (ok != true) return;
    await deleteScan(ref, scan.spotId);
  }
}
