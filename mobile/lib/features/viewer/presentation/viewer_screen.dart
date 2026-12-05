import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/services/app_paths.dart';
import '../../../core/theme/tokens.dart';
import '../../map/domain/db_color_scale.dart';
import '../../spots/data/spot_providers.dart';
import '../data/viewer_model_provider.dart';

/// Asset holding the self-contained three.js page (see tool/viewer_bundle).
const String viewerHtmlAsset = 'assets/viewer/viewer.html';

/// Builds the widget that renders the `.glb` at an absolute file path.
typedef GlbViewerBuilder = Widget Function(BuildContext context, String path);

/// The platform viewer used by [ViewerScreen]. Tests override it with a fake
/// so no platform view is needed.
final glbViewerBuilderProvider = Provider<GlbViewerBuilder>(
  (ref) =>
      (context, path) => WebGlbViewer(key: ValueKey(path), path: path),
);

/// Shows the 3D scan of one spot.
class ViewerScreen extends ConsumerWidget {
  const ViewerScreen({super.key, required this.spotId});

  final String spotId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = int.tryParse(spotId);
    if (id == null) return const _Message('Spot not found');
    final spot = ref.watch(spotByIdProvider(id));
    final paths = ref.watch(appPathsProvider);
    if (spot.hasError || paths.hasError) {
      return const _Message('Could not load this scan.');
    }
    if (!spot.hasValue || !paths.hasValue) {
      return Scaffold(
        appBar: AppBar(title: const Text('3D viewer')),
        body: const Center(child: Text('Loading scan...')),
      );
    }
    final data = spot.requireValue;
    if (data == null) return const _Message('Spot not found');
    final glbPath = data.glbPath;
    if (glbPath == null) return const _Message('This spot has no 3D scan.');
    final absolute = paths.requireValue.toAbsolute(glbPath);
    return _FileViewer(spotId: id, path: absolute);
  }
}

class _FileViewer extends ConsumerStatefulWidget {
  const _FileViewer({required this.spotId, required this.path});

  final int spotId;
  final String path;

  @override
  ConsumerState<_FileViewer> createState() => _FileViewerState();
}

class _FileViewerState extends ConsumerState<_FileViewer> {
  bool _showWaypoints = true;

  @override
  Widget build(BuildContext context) {
    final path = widget.path;
    if (!File(path).existsSync()) {
      return const _Message('Scan file not found');
    }
    final waypoints = ref.watch(spotWaypointsProvider(widget.spotId));
    final hasWaypoints = waypoints.value?.isNotEmpty ?? false;
    var shownPath = path;
    var preparing = waypoints.isLoading;
    if (hasWaypoints && _showWaypoints) {
      final display = ref.watch(
        viewerDisplayPathProvider((spotId: widget.spotId, originalPath: path)),
      );
      if (display.isLoading) {
        preparing = true;
      } else if (display.hasValue) {
        shownPath = display.requireValue;
      }
    }
    return Scaffold(
      appBar: AppBar(title: const Text('3D viewer')),
      body: Column(
        children: [
          if (hasWaypoints)
            SwitchListTile(
              title: const Text('Show waypoints'),
              value: _showWaypoints,
              onChanged: (v) => setState(() => _showWaypoints = v),
            ),
          if (hasWaypoints && _showWaypoints) const _DbLegend(),
          Expanded(
            child: preparing
                ? const Center(child: Text('Loading scan...'))
                : ref.watch(glbViewerBuilderProvider)(context, shownPath),
          ),
        ],
      ),
    );
  }
}

/// Legend of the four noise bands used by the waypoint markers.
class _DbLegend extends StatelessWidget {
  const _DbLegend();

  static String _label(DbBand band) => switch (band) {
    DbBand.green => '< ${DbColorScale.yellowFrom.round()} dB',
    DbBand.yellow =>
      '${DbColorScale.yellowFrom.round()} to '
          '${DbColorScale.orangeFrom.round()} dB',
    DbBand.orange =>
      '${DbColorScale.orangeFrom.round()} to '
          '${DbColorScale.redFrom.round()} dB',
    DbBand.red => '${DbColorScale.redFrom.round()}+ dB',
  };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Wrap(
        spacing: 16,
        runSpacing: 4,
        children: [
          for (final band in DbBand.values)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: DbColorScale.colorForBand(band),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(_label(band)),
              ],
            ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('3D viewer')),
      body: Center(child: Text(text)),
    );
  }
}

/// Renders a `.glb` (meshes or point clouds) in a WebView from bundled
/// assets only. Orbit, zoom and pan use touch gestures.
class WebGlbViewer extends StatefulWidget {
  const WebGlbViewer({super.key, required this.path});

  final String path;

  @override
  State<WebGlbViewer> createState() => _WebGlbViewerState();
}

class _WebGlbViewerState extends State<WebGlbViewer> {
  late final WebViewController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AsfColors.main)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (_) => NavigationDecision.prevent,
          onPageFinished: (_) => _sendModel(),
        ),
      )
      ..addJavaScriptChannel('Viewer', onMessageReceived: _onMessage);
    _loadPage();
  }

  Future<void> _loadPage() async {
    try {
      final html = await rootBundle.loadString(viewerHtmlAsset);
      await _controller.loadHtmlString(html);
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _sendModel() async {
    try {
      final bytes = await File(widget.path).readAsBytes();
      await _controller.runJavaScript("loadGlb('${base64Encode(bytes)}')");
    } catch (e) {
      _fail(e);
    }
  }

  void _onMessage(JavaScriptMessage message) {
    if (message.message.startsWith('error:')) {
      _fail(message.message.substring(6));
    }
  }

  void _fail(Object error) {
    debugPrint('GLB viewer error: $error');
    if (mounted) setState(() => _error = 'Could not display this scan.');
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (error != null) return Center(child: Text(error));
    return WebViewWidget(
      controller: _controller,
      gestureRecognizers: {
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      },
    );
  }
}
