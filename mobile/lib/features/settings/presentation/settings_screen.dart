import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/widgets/gel_button.dart';
import '../../../core/theme/widgets/glass_panel.dart';
import '../data/settings_repository.dart';

String thresholdLabel(int bytes) => bytes >= bytesPerGb
    ? '${bytes ~/ bytesPerGb} GB'
    : '${bytes ~/ bytesPerMb} MB';

/// App settings: storage threshold and About information.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final threshold =
        ref.watch(storageThresholdBytesProvider).value ??
        defaultStorageThresholdBytes;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Storage threshold'),
                const SizedBox(height: 4),
                const Text('Warn when 3D scans use more than this.'),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in storageThresholdOptions)
                      Semantics(
                        selected: option == threshold,
                        child: GelButton(
                          key: ValueKey('threshold-$option'),
                          onPressed: () => ref
                              .read(storageThresholdBytesProvider.notifier)
                              .setThreshold(option),
                          child: Text(
                            option == threshold
                                ? '✓ ${thresholdLabel(option)}'
                                : thresholdLabel(option),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('About'),
                const SizedBox(height: 8),
                const Text('Map data © OpenStreetMap contributors'),
                const SizedBox(height: 12),
                GelButton(
                  onPressed: () => showLicensePage(context: context),
                  child: const Text('Open-source licenses'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
