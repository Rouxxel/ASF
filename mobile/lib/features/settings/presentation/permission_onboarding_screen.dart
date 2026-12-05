import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/theme/widgets/gel_button.dart';
import '../../../core/theme/widgets/glass_panel.dart';

/// First-run screen that explains and requests the microphone and location
/// permissions needed for walks.
class PermissionOnboardingScreen extends ConsumerStatefulWidget {
  const PermissionOnboardingScreen({super.key});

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
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Permissions')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: GlassPanel(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Before you start', style: text.headlineSmall),
                  const SizedBox(height: 16),
                  Text(
                    'Microphone: to measure how loud a place is while you '
                    'walk. No audio is recorded or stored, only the decibel '
                    'level.',
                    style: text.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Location: to place those readings on the map where you '
                    'took them.',
                    style: text.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Everything stays on your phone. Nothing is uploaded.',
                    style: text.bodyMedium,
                  ),
                  if (_denied) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Both permissions are needed. You can turn them on in '
                      'the app settings.',
                      style: text.bodyMedium,
                    ),
                  ],
                  const SizedBox(height: 24),
                  GelButton(
                    onPressed: _busy ? null : _grant,
                    child: Text(_denied ? 'Try again' : 'Grant permissions'),
                  ),
                  if (_denied) ...[
                    const SizedBox(height: 12),
                    GelButton(
                      onPressed: () =>
                          ref.read(permissionServiceProvider).openSettings(),
                      child: const Text('Open settings'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
