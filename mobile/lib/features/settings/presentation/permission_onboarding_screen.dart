import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets/aero_background.dart';
import '../../../core/theme/widgets/aero_top_bar.dart';
import '../../../core/theme/widgets/gel_button.dart';
import '../../../core/theme/widgets/glass_panel.dart';

/// First-run screen that explains and requests the microphone and location
/// permissions needed for walks.
class PermissionOnboardingScreen extends ConsumerStatefulWidget {
  const PermissionOnboardingScreen({super.key});

  /// Brand mark image shown above (portrait) or beside (landscape) the card.
  static const String brandAsset = 'assets/images/asf_init_icon.png';

  /// Key of the brand mark.
  static const Key brandMarkKey = ValueKey('onboarding.brandMark');

  /// Keys of the LED icons for the microphone and location explanations.
  static const Key microphoneLedKey = ValueKey('onboarding.led.microphone');
  static const Key locationLedKey = ValueKey('onboarding.led.location');

  @override
  ConsumerState<PermissionOnboardingScreen> createState() =>
      _PermissionOnboardingScreenState();
}

class _PermissionOnboardingScreenState
    extends ConsumerState<PermissionOnboardingScreen>
    with WidgetsBindingObserver {
  bool _busy = false;
  bool _denied = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-check when the user returns from the system settings page.
    if (state == AppLifecycleState.resumed && _denied && !_busy) {
      _check();
    }
  }

  Future<void> _check() async {
    final service = ref.read(permissionServiceProvider);
    for (final permission in requiredPermissions) {
      if (!await service.isGranted(permission)) return;
    }
    _finish();
  }

  Future<void> _grant() async {
    if (_busy) return;
    setState(() => _busy = true);
    final service = ref.read(permissionServiceProvider);
    var allGranted = true;
    for (final permission in requiredPermissions) {
      if (!await service.request(permission)) allGranted = false;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _denied = !allGranted;
    });
    if (allGranted) _finish();
  }

  void _finish() {
    if (!mounted) return;
    ref.invalidate(requiredPermissionsGrantedProvider);
    context.go(AppRoutes.map);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AsfColors.obsidianVoid,
      appBar: AeroTopBar(
        title: 'Welcome',
        status: AeroStatusLed(
          label: _denied ? 'DENIED' : 'SETUP',
          color: _denied ? AsfColors.crimsonPulse : AsfColors.phosphorEmerald,
          active: _denied,
        ),
      ),
      body: AeroBackground(
        child: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final landscape = constraints.maxWidth > constraints.maxHeight;
              return landscape
                  ? _landscape(constraints)
                  : _portrait(constraints);
            },
          ),
        ),
      ),
    );
  }

  Widget _portrait(BoxConstraints constraints) {
    final markSize = (constraints.maxHeight * 0.2).clamp(72.0, 128.0);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: _BrandMark(size: markSize)),
              const SizedBox(height: 20),
              _card(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _landscape(BoxConstraints constraints) {
    final markSize = (constraints.maxHeight * 0.45).clamp(64.0, 160.0);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          _BrandMark(size: markSize),
          const SizedBox(width: 20),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: _card(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card() {
    final text = Theme.of(context).textTheme;
    final body = text.bodyMedium?.copyWith(
      color: AsfColors.textPrimary,
      shadows: AsfShadows.text,
    );
    return GlassPanel(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Before you start',
            style: text.headlineSmall?.copyWith(
              color: AsfColors.textPrimary,
              shadows: AsfShadows.text,
            ),
          ),
          const SizedBox(height: 16),
          _PermissionRow(
            ledKey: PermissionOnboardingScreen.microphoneLedKey,
            icon: Icons.mic,
            title: 'Microphone',
            body:
                'To measure how loud a place is while you walk. No audio is '
                'recorded or stored, only the decibel level.',
          ),
          const SizedBox(height: 14),
          _PermissionRow(
            ledKey: PermissionOnboardingScreen.locationLedKey,
            icon: Icons.location_on,
            title: 'Location',
            body: 'To place those readings on the map where you took them.',
          ),
          const SizedBox(height: 14),
          Text(
            'Everything stays on your phone. Nothing is uploaded.',
            style: body?.copyWith(color: AsfColors.textMuted),
          ),
          if (_denied) ...[
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 20,
                  color: AsfColors.crimsonPulse,
                  shadows: AsfShadows.text,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Both permissions are needed. You can turn them on in '
                    'the app settings.',
                    style: body,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 20),
          GelButton(
            onPressed: _busy ? null : _grant,
            child: _ButtonLabel(_denied ? 'Try again' : 'Grant permissions'),
          ),
          if (_denied) ...[
            const SizedBox(height: 12),
            GelButton(
              onPressed: () =>
                  ref.read(permissionServiceProvider).openSettings(),
              child: const _ButtonLabel('Open settings'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Brand mark in a circular chrome bezel.
class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: PermissionOnboardingScreen.brandMarkKey,
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: AsfGradients.liquidChrome,
        border: Border.fromBorderSide(BorderSide(color: AsfColors.specularRim)),
        boxShadow: AsfShadows.depth,
      ),
      child: ClipOval(
        child: Image.asset(
          PermissionOnboardingScreen.brandAsset,
          fit: BoxFit.cover,
          cacheWidth: 384,
          semanticLabel: 'ASF',
        ),
      ),
    );
  }
}

/// One permission explanation: a glowing LED icon in a recessed well, a
/// title and the reason text.
class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.ledKey,
    required this.icon,
    required this.title,
    required this.body,
  });

  final Key ledKey;
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _LedIcon(key: ledKey, icon: icon),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: text.titleSmall?.copyWith(
                  color: AsfColors.textPrimary,
                  fontWeight: FontWeight.w700,
                  shadows: AsfShadows.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                body,
                style: text.bodyMedium?.copyWith(
                  color: AsfColors.textPrimary,
                  shadows: AsfShadows.text,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Emerald LED-backlit icon inside a recessed chrome-rimmed VFD well.
class _LedIcon extends StatelessWidget {
  const _LedIcon({super.key, required this.icon});

  final IconData icon;

  static const double _size = 40;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _size,
      height: _size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: AsfGradients.vfdWell,
        border: Border.all(color: AsfColors.chromeLight, width: 1.5),
        boxShadow: AsfShadows.glowExtra,
      ),
      child: Icon(
        icon,
        size: 22,
        color: AsfColors.phosphorEmerald,
        shadows: AsfShadows.vfdGlow(AsfColors.phosphorEmerald),
      ),
    );
  }
}

/// Single-line button label that scales down instead of wrapping.
class _ButtonLabel extends StatelessWidget {
  const _ButtonLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(label, maxLines: 1, softWrap: false),
    );
  }
}
