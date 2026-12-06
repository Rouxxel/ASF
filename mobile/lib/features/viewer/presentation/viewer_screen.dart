import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/services/app_paths.dart';
import '../../../core/theme/asf_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/aero_background.dart';
import '../../../core/theme/widgets/aero_toggle.dart';
import '../../../core/theme/widgets/aero_top_bar.dart';
import '../../../core/theme/widgets/glass_panel.dart';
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

/// Header title of the viewer screen (shown uppercase by [AeroTopBar]).
const String _title = '3D viewer';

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
      return const _Message('Loading scan...', loading: true);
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

  /// Width of the side panel in landscape.
  static const double _sidePanelWidth = 220;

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
    final frame = _ViewerFrame(
      child: preparing
          ? const Center(child: _StatusPanel('Loading scan...', loading: true))
          : ref.watch(glbViewerBuilderProvider)(context, shownPath),
    );
    final controls = hasWaypoints
        ? _ControlsPanel(
            showWaypoints: _showWaypoints,
            onChanged: (v) => setState(() => _showWaypoints = v),
          )
        : null;
    return _ViewerScaffold(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final landscape = constraints.maxWidth > constraints.maxHeight;
          if (controls == null) return frame;
          if (landscape) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: frame),
                const SizedBox(width: 12),
                SizedBox(
                  width: _sidePanelWidth,
                  child: SingleChildScrollView(child: controls),
                ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: constraints.maxHeight / 2,
                ),
                child: SingleChildScrollView(child: controls),
              ),
              const SizedBox(height: 12),
              Expanded(child: frame),
            ],
          );
        },
      ),
    );
  }
}

/// Header bar over the orientation-aware backdrop, with [child] inset from
/// the screen edges.
class _ViewerScaffold extends StatelessWidget {
  const _ViewerScaffold({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AsfColors.obsidianVoid,
      appBar: const AeroTopBar(title: _title),
      body: AeroBackground(
        child: SafeArea(
          top: false,
          child: Padding(padding: const EdgeInsets.all(12), child: child),
        ),
      ),
    );
  }
}

/// Chrome-bezeled recessed frame around the viewer: a liquid-chrome bezel,
/// an obsidian well and a painted inner shadow along the top edge.
class _ViewerFrame extends StatelessWidget {
  const _ViewerFrame({required this.child});

  final Widget child;

  static const double _bezel = 6;
  static const double _outerRadius = 20;
  static const double _innerRadius = _outerRadius - _bezel;
  static const double _innerShadowHeight = 14;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radius.circular(_outerRadius)),
        gradient: AsfGradients.liquidChrome,
        border: Border.all(color: AsfColors.specularRim),
        boxShadow: AsfShadows.depth,
      ),
      child: Padding(
        padding: const EdgeInsets.all(_bezel),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.all(Radius.circular(_innerRadius)),
            border: Border.all(color: AsfColors.chromeDark, width: 2),
          ),
          child: ClipRRect(
            borderRadius: const BorderRadius.all(
              Radius.circular(_innerRadius - 2),
            ),
            child: ColoredBox(
              color: AsfColors.obsidianVoid,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  child,
                  // Flutter has no inset shadow: paint the recess edge.
                  IgnorePointer(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: SizedBox(
                        height: _innerShadowHeight,
                        width: double.infinity,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                AsfColors.scrim,
                                AsfColors.scrim.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Glass panel with the waypoint toggle and, while waypoints are shown, the
/// noise band legend.
class _ControlsPanel extends StatelessWidget {
  const _ControlsPanel({required this.showWaypoints, required this.onChanged});

  final bool showWaypoints;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AeroToggle(
            value: showWaypoints,
            onChanged: onChanged,
            label: 'Show waypoints',
            icon: Icons.place,
          ),
          if (showWaypoints) ...[const SizedBox(height: 10), const _DbLegend()],
        ],
      ),
    );
  }
}

/// Legend of the four noise bands used by the waypoint markers.
class _DbLegend extends StatelessWidget {
  const _DbLegend();

  static const double _ledSize = 10;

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
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: AsfColors.textPrimary,
      fontFamily: asfMonoFamily,
      shadows: AsfShadows.text,
    );
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        for (final band in DbBand.values)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: _ledSize,
                height: _ledSize,
                decoration: BoxDecoration(
                  color: DbColorScale.colorForBand(band),
                  shape: BoxShape.circle,
                  border: Border.all(color: AsfColors.specularRim),
                  boxShadow: [
                    BoxShadow(
                      color: DbColorScale.colorForBand(band)
                          .withValues(alpha: 0.6),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Text(_label(band), maxLines: 1, softWrap: false, style: style),
            ],
          ),
      ],
    );
  }
}

/// Text with a static icon (an hourglass while [loading]) in a smoked glass panel; used for
/// loading and error states.
class _StatusPanel extends StatelessWidget {
  const _StatusPanel(this.text, {this.loading = false});

  final String text;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: GlassPanel(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              loading ? Icons.hourglass_empty : Icons.view_in_ar,
              size: 20,
              color: AsfColors.crimsonPulse,
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: AsfColors.textPrimary,
                  shadows: AsfShadows.text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full screen with a single [_StatusPanel] (errors and initial loading).
class _Message extends StatelessWidget {
  const _Message(this.text, {this.loading = false});

  final String text;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return _ViewerScaffold(
      child: Center(
        child: SingleChildScrollView(
          child: _StatusPanel(text, loading: loading),
        ),
      ),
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
    if (error != null) {
      return Center(child: SingleChildScrollView(child: _StatusPanel(error)));
    }
    return WebViewWidget(
      controller: _controller,
      gestureRecognizers: {
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      },
    );
  }
}
