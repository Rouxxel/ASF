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
import '../../spots/data/spot_providers.dart';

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
    return _FileViewer(path: absolute);
  }
}

class _FileViewer extends ConsumerWidget {
  const _FileViewer({required this.path});

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!File(path).existsSync()) {
      return const _Message('Scan file not found');
    }
    return Scaffold(
      appBar: AppBar(title: const Text('3D viewer')),
      body: ref.watch(glbViewerBuilderProvider)(context, path),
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
