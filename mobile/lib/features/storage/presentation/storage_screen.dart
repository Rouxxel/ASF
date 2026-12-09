import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/services/app_paths.dart';
import '../../../core/theme/asf_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/aero_background.dart';
import '../../../core/theme/widgets/aero_capacity_bar.dart';
import '../../../core/theme/widgets/aero_faceplate.dart';
import '../../../core/theme/widgets/aero_hardware_key.dart';
import '../../../core/theme/widgets/aero_lcd_display.dart';
import '../../../core/theme/widgets/aero_toggle.dart';
import '../../../core/theme/widgets/aero_top_bar.dart';
import '../../../core/theme/widgets/glass_panel.dart';
import '../../map/presentation/filter_providers.dart';
import '../../settings/data/settings_repository.dart';
import '../../spots/data/spot_providers.dart';
import '../../spots/domain/spot.dart';
import '../../walk/presentation/walk_controller.dart';
import '../data/data_export.dart';
import '../data/storage_actions.dart';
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

/// Whether [usage] has anything the export would write: walks, readings
/// (including one-off readings), spots (which own the scan waypoints), or
/// photo and scan files.
bool hasExportableData(StorageUsage usage) =>
    usage.walkCount > 0 ||
    usage.readingCount > 0 ||
    usage.spots.isNotEmpty ||
    usage.photoBytes > 0 ||
    usage.glbBytes > 0;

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
/// against the user's threshold and lets the user delete individual scans
/// or whole categories of data.
///
/// Obsidian Aero layout (AESTHETIC.md 7.E): hardware header bar with a limit
/// status LED, a glass summary panel with a capacity bar and LCD rows per
/// category, a "DATA" faceplate with bulk delete keys, and a glass list of
/// scans with hardware delete keys.
class StorageScreen extends ConsumerWidget {
  const StorageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usage = ref.watch(storageUsageProvider);
    final threshold =
        ref.watch(storageThresholdBytesProvider).value ??
        defaultStorageThresholdBytes;
    final data = usage.value;
    return Scaffold(
      backgroundColor: AsfColors.obsidianVoid,
      appBar: AeroTopBar(
        title: 'Storage',
        status: data == null
            ? const AeroStatusLed(label: 'MEASURING', active: false)
            : data.totalBytes > threshold
            ? const AeroStatusLed(
                key: Key('storage_status_led'),
                label: 'OVER LIMIT',
                color: AsfColors.crimsonPulse,
              )
            : const AeroStatusLed(
                key: Key('storage_status_led'),
                label: 'WITHIN LIMIT',
              ),
      ),
      body: AeroBackground(
        child: SafeArea(
          top: false,
          child: usage.when(
            loading: () => const _Message('Measuring storage...'),
            error: (e, _) => _Message('Could not read storage: $e'),
            data: (data) => _Body(usage: data, threshold: threshold),
          ),
        ),
      ),
    );
  }
}

String _plural(int count, String noun) =>
    '$count ${count == 1 ? noun : '${noun}s'}';

const TextStyle _labelStyle = TextStyle(
  fontFamily: asfSansFamily,
  color: AsfColors.textPrimary,
  shadows: AsfShadows.text,
);

const TextStyle _mutedStyle = TextStyle(
  fontFamily: asfSansFamily,
  fontSize: 12,
  color: AsfColors.textMuted,
  shadows: AsfShadows.text,
);

const TextStyle _sectionStyle = TextStyle(
  fontFamily: asfMonoFamily,
  fontSize: 12,
  fontWeight: FontWeight.w700,
  letterSpacing: 1.6,
  color: AsfColors.textMuted,
  shadows: AsfShadows.text,
);

/// Centered status text in a glass panel (loading and error states).
class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: GlassPanel(
          child: Text(text, textAlign: TextAlign.center, style: _labelStyle),
        ),
      ),
    );
  }
}

/// One labelled size line of the storage breakdown; the size sits in a small
/// recessed LCD well.
class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    super.key,
    required this.label,
    required this.bytes,
    this.detail,
    this.glowColor = AsfColors.amberPeak,
    this.emphasize = false,
  });

  final String label;
  final int bytes;
  final String? detail;
  final Color glowColor;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final extra = detail;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: emphasize
                      ? _labelStyle.copyWith(fontWeight: FontWeight.w700)
                      : _labelStyle,
                ),
                if (extra != null) Text(extra, style: _mutedStyle),
              ],
            ),
          ),
          const SizedBox(width: 12),
          AeroLcdDisplay(
            value: formatBytes(bytes),
            glowColor: glowColor,
            valueFontSize: emphasize ? 18 : 15,
          ),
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
    final glow = exceeded ? AsfColors.crimsonPulse : AsfColors.phosphorEmerald;
    final fraction = threshold <= 0 ? 1.0 : usage.totalBytes / threshold;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        GlassPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AeroLcdDisplay(
                key: const Key('storage_total'),
                label: 'USED OF LIMIT',
                value:
                    '${formatBytes(usage.totalBytes)} of '
                    '${formatBytes(threshold)}',
                glowColor: glow,
                valueFontSize: 22,
              ),
              const SizedBox(height: 12),
              AeroCapacityBar(value: fraction, semanticsLabel: 'Storage used'),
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
                    '${_plural(usage.walkCount, 'walk')} \u00B7 '
                    '${_plural(usage.readingCount, 'reading')}',
                bytes: usage.walkDataBytes,
              ),
              _BreakdownRow(
                key: const Key('storage_tile_cache'),
                label: 'Map tile cache',
                bytes: usage.tileCacheBytes,
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AsfColors.crimsonHairline,
                    boxShadow: [
                      BoxShadow(
                        color: AsfColors.crimsonHairline,
                        blurRadius: 4,
                      ),
                    ],
                  ),
                  child: SizedBox(height: 1),
                ),
              ),
              _BreakdownRow(
                key: const Key('storage_breakdown_total'),
                label: 'Total',
                bytes: usage.totalBytes,
                glowColor: glow,
                emphasize: true,
              ),
              if (exceeded) ...[
                const SizedBox(height: 12),
                const Row(
                  key: Key('storage_warning'),
                  children: [
                    Icon(
                      Icons.warning_amber,
                      color: AsfColors.crimsonPulse,
                      shadows: AsfShadows.text,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Storage limit exceeded. Delete scans to free space.',
                        style: TextStyle(
                          fontFamily: asfSansFamily,
                          color: AsfColors.crimsonPulse,
                          shadows: AsfShadows.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 8),
          child: Text('3D SCANS', style: _sectionStyle),
        ),
        if (scans.isEmpty)
          const GlassPanel(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('No scans stored.', style: _mutedStyle)),
          )
        else
          for (final scan in scans)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ScanTile(
                scan: scan,
                onDelete: () => _confirmDelete(context, ref, scan),
              ),
            ),
        const SizedBox(height: 20),
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 8),
          child: Text('DATA', style: _sectionStyle),
        ),
        AeroFaceplate(
          key: const Key('storage_data_section'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AeroHardwareKey(
                key: const Key('storage_export'),
                icon: Icons.ios_share,
                label: 'EXPORT DATA',
                ledColor: AsfColors.phosphorEmerald,
                onPressed: hasExportableData(usage)
                    ? () => _runExport(context)
                    : null,
              ),
              if (!hasExportableData(usage))
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Nothing to export',
                    key: Key('storage_export_hint'),
                    textAlign: TextAlign.center,
                    style: _mutedStyle,
                  ),
                ),
              const SizedBox(height: 10),
              _deleteKeys(context, ref),
            ],
          ),
        ),
      ],
    );
  }

  Widget _deleteKeys(BuildContext context, WidgetRef ref) {
    return Row(
      children: [
        Expanded(
          child: AeroHardwareKey(
            key: const Key('storage_delete_walks'),
            icon: Icons.directions_walk,
            label: 'DELETE WALKS',
            onPressed: () => _runDataAction(context, ref, _DataAction.walks),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: AeroHardwareKey(
            key: const Key('storage_delete_scans'),
            icon: Icons.view_in_ar,
            label: 'DELETE SCANS',
            onPressed: () => _runDataAction(context, ref, _DataAction.scans),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: AeroHardwareKey(
            key: const Key('storage_delete_all'),
            icon: Icons.delete_forever,
            label: 'DELETE ALL',
            onPressed: () => _runDataAction(context, ref, _DataAction.all),
          ),
        ),
      ],
    );
  }

  /// Asks whether to include photos and scans and whether to export only
  /// the data matching the map filters, builds the export zip with a
  /// progress dialog, opens the share sheet and deletes the zip afterwards.
  ///
  /// Every failure (including errors, not just exceptions, and the
  /// [exportTimeout]) closes the progress dialog and shows a message. The
  /// dialog is removed by identity and a frame without it is rendered
  /// before the share sheet opens: Android pauses the activity as soon as
  /// the sheet starts, so a dialog still in its exit transition would stay
  /// on screen.
  Future<void> _runExport(BuildContext context) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    final options = await showDialog<_ExportOptions>(
      context: context,
      barrierColor: AsfColors.scrim,
      builder: (ctx) => const _ExportDialog(),
    );
    if (options == null || !context.mounted || !navigator.mounted) {
      return;
    }
    final filter = options.onlyFiltered
        ? container.read(mapFilterProvider)
        : null;

    final progress = ValueNotifier<ExportProgress>(
      const ExportProgress(ExportStage.reading, 0),
    );
    final progressRoute = DialogRoute<void>(
      context: context,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      barrierDismissible: false,
      barrierColor: AsfColors.scrim,
      builder: (ctx) => _ExportProgressDialog(progress: progress),
    );
    unawaited(navigator.push(progressRoute));
    void closeProgress() {
      if (progressRoute.isActive) navigator.removeRoute(progressRoute);
    }

    void showError(String text) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
    }

    File? zip;
    var finished = false;
    try {
      final result = await () async {
        final exporter = await container.read(dataExporterProvider.future);
        return exporter.export(
          includeMedia: options.includeMedia,
          filter: filter,
          // An export abandoned after the timeout may still report progress.
          onProgress: (value) {
            if (!finished) progress.value = value;
          },
        );
      }().timeout(exportTimeout);
      zip = result.zip;
      closeProgress();
      await WidgetsBinding.instance.endOfFrame;
      await container.read(exportSharerProvider).shareFile(result.zip);
    } on NothingToExportException catch (e) {
      showError(e.toString());
    } on TimeoutException {
      showError('Could not export: timed out');
    } catch (e) {
      showError('Could not export: $e');
    } finally {
      finished = true;
      closeProgress();
      progress.dispose();
      final file = zip;
      if (file != null && await file.exists()) await file.delete();
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    SpotStorageUsage scan,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierColor: AsfColors.scrim,
      builder: (ctx) => _ConfirmDeleteDialog(
        title: 'Delete scan?',
        message:
            'The 3D scan of "${scan.title}" '
            '(${formatBytes(scan.glbBytes)}) '
            'will be removed. The spot is kept.',
      ),
    );
    if (ok != true) return;
    await deleteScan(ref, scan.spotId);
  }

  /// Confirms and runs one bulk delete [action], then refreshes the usage.
  /// Walk data (and therefore "delete all") is refused while a walk runs.
  Future<void> _runDataAction(
    BuildContext context,
    WidgetRef ref,
    _DataAction action,
  ) async {
    // The body may be rebuilt (or replaced while the usage reloads) during
    // the awaits below, so use the container instead of this widget's ref.
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    void show(String text) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
    }

    bool walkActive() =>
        action != _DataAction.scans &&
        container.read(walkControllerProvider).isActive;

    if (walkActive()) {
      show(walkActiveMessage);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      barrierColor: AsfColors.scrim,
      builder: (ctx) => _ConfirmDeleteDialog(
        title: action.title,
        message: action.message(usage),
      ),
    );
    if (ok != true) return;
    if (walkActive()) {
      show(walkActiveMessage);
      return;
    }
    try {
      final actions = await container.read(storageActionsProvider.future);
      switch (action) {
        case _DataAction.walks:
          await actions.deleteWalkData();
        case _DataAction.scans:
          await actions.deleteScans();
        case _DataAction.all:
          await actions.deleteAllData();
      }
      show(action.doneMessage);
    } on Exception catch (e) {
      show('Could not delete: $e');
    } finally {
      container.invalidate(storageUsageProvider);
    }
  }
}

/// Shown instead of a delete dialog while a walk is recording.
const String walkActiveMessage = 'Stop the walk before deleting walk data.';

/// Bulk delete actions of the DATA section.
enum _DataAction {
  walks('Delete walk data?', 'Walk data deleted'),
  scans('Delete all 3D scans?', '3D scans deleted'),
  all('Delete all data?', 'All data deleted');

  const _DataAction(this.title, this.doneMessage);

  final String title;
  final String doneMessage;

  /// States exactly what will be removed and what is kept.
  String message(StorageUsage u) {
    final spots = u.spots.length;
    return switch (this) {
      _DataAction.walks =>
        'All ${_plural(u.walkCount, 'walk')} and '
            '${_plural(u.readingCount, 'sound reading')} (with their GPS '
            'positions) will be removed. Spots, photos, 3D scans and the '
            'map tile cache are kept.',
      _DataAction.scans =>
        'All 3D scan files (${formatBytes(u.glbBytes)}) and their scan '
            'waypoints will be removed. The spots and their photos are kept.',
      _DataAction.all =>
        'Everything will be removed: ${_plural(u.walkCount, 'walk')}, '
            '${_plural(u.readingCount, 'sound reading')}, '
            '${_plural(spots, 'spot')} with their photos and 3D scans, scan '
            'waypoints, and the map tile cache '
            '(${formatBytes(u.totalBytes)} in total). Settings are kept.',
    };
  }
}

/// Glass row for one stored scan with a hardware delete key.
class _ScanTile extends StatelessWidget {
  const _ScanTile({required this.scan, required this.onDelete});

  final SpotStorageUsage scan;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
      child: Row(
        children: [
          const Icon(
            Icons.view_in_ar,
            color: AsfColors.textMuted,
            shadows: AsfShadows.text,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  scan.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _labelStyle.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  formatBytes(scan.glbBytes),
                  maxLines: 1,
                  style: _mutedStyle.copyWith(fontFamily: asfMonoFamily),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: 'Delete scan',
            excludeFromSemantics: true,
            child: AeroHardwareKey(
              key: Key('delete_scan_${scan.spotId}'),
              icon: Icons.delete_outline,
              label: 'DELETE',
              onPressed: onDelete,
            ),
          ),
        ],
      ),
    );
  }
}

/// Smoked-glass confirmation dialog; pops `true` to delete, `false` to keep.
class _ConfirmDeleteDialog extends StatelessWidget {
  const _ConfirmDeleteDialog({required this.title, required this.message});

  final String title;

  /// States exactly what will be removed.
  final String message;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AsfColors.black.withValues(alpha: 0),
      surfaceTintColor: AsfColors.black.withValues(alpha: 0),
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: GlassPanel(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: _labelStyle.copyWith(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        message,
                        style: _labelStyle.copyWith(color: AsfColors.textMuted),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AeroHardwareKey(
                    icon: Icons.close,
                    label: 'Cancel',
                    ledColor: AsfColors.phosphorEmerald,
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                  const SizedBox(width: 12),
                  AeroHardwareKey(
                    icon: Icons.delete_forever,
                    label: 'Delete',
                    active: true,
                    onPressed: () => Navigator.of(context).pop(true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Choices made in the export dialog.
class _ExportOptions {
  const _ExportOptions({
    required this.includeMedia,
    required this.onlyFiltered,
  });

  final bool includeMedia;

  /// Export only the data matching the active map filter.
  final bool onlyFiltered;
}

/// Export options dialog; pops [_ExportOptions] to export, or null to
/// cancel. "Only data matching the map filters" is off by default and can
/// only be switched on while a map filter is active.
class _ExportDialog extends ConsumerStatefulWidget {
  const _ExportDialog();

  @override
  ConsumerState<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends ConsumerState<_ExportDialog> {
  bool _includeMedia = false;
  bool _onlyFiltered = false;

  @override
  Widget build(BuildContext context) {
    final filterActive = ref.watch(mapFilterProvider).isActive;
    final onlyFiltered = _onlyFiltered && filterActive;
    return _GlassDialog(
      content: [
        Text(
          'Export data?',
          style: _labelStyle.copyWith(
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          onlyFiltered
              ? 'The walks, sound readings, spots and scan waypoints matching '
                    'the map filters are saved as CSV files in one zip, then '
                    'the share sheet opens.'
              : 'All walks, sound readings, spots and scan waypoints are '
                    'saved as CSV files in one zip, then the share sheet '
                    'opens.',
          style: _labelStyle.copyWith(color: AsfColors.textMuted),
        ),
        const SizedBox(height: 14),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AeroToggle(
            key: const Key('export_include_media'),
            value: _includeMedia,
            label: 'Include photos and 3D scans',
            icon: Icons.photo_library_outlined,
            onChanged: (value) => setState(() => _includeMedia = value),
          ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AeroToggle(
            key: const Key('export_only_filtered'),
            value: onlyFiltered,
            label: 'Only data matching the map filters',
            icon: Icons.filter_alt_outlined,
            onChanged: filterActive
                ? (value) => setState(() => _onlyFiltered = value)
                : null,
          ),
        ),
        if (!filterActive)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'No map filter is active.',
              key: Key('export_no_filter_hint'),
              style: _mutedStyle,
            ),
          ),
      ],
      actions: [
        AeroHardwareKey(
          icon: Icons.close,
          label: 'Cancel',
          ledColor: AsfColors.phosphorEmerald,
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 12),
        AeroHardwareKey(
          key: const Key('export_confirm'),
          icon: Icons.ios_share,
          label: 'Export',
          active: true,
          ledColor: AsfColors.phosphorEmerald,
          onPressed: () => Navigator.of(context).pop(
            _ExportOptions(
              includeMedia: _includeMedia,
              onlyFiltered: onlyFiltered,
            ),
          ),
        ),
      ],
    );
  }
}

/// Non-dismissible dialog showing the export stage and progress.
class _ExportProgressDialog extends StatelessWidget {
  const _ExportProgressDialog({required this.progress});

  final ValueListenable<ExportProgress> progress;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: _GlassDialog(
        content: [
          Text(
            'Exporting data',
            style: _labelStyle.copyWith(
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<ExportProgress>(
            valueListenable: progress,
            builder: (context, value, _) => Column(
              key: const Key('export_progress'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  value.label,
                  style: _labelStyle.copyWith(color: AsfColors.textMuted),
                ),
                const SizedBox(height: 10),
                if (value.fraction case final fraction?)
                  AeroCapacityBar(
                    value: fraction,
                    warningThreshold: 1,
                    semanticsLabel: 'Export progress',
                  )
                else
                  const LinearProgressIndicator(
                    color: AsfColors.phosphorEmerald,
                    backgroundColor: AsfColors.obsidianVoid,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Smoked-glass dialog shell: scrollable [content] and a right-aligned row
/// of [actions].
class _GlassDialog extends StatelessWidget {
  const _GlassDialog({required this.content, this.actions = const []});

  final List<Widget> content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AsfColors.black.withValues(alpha: 0),
      surfaceTintColor: AsfColors.black.withValues(alpha: 0),
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: GlassPanel(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: content,
                  ),
                ),
              ),
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: actions,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
