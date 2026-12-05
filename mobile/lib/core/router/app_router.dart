import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/map/presentation/map_screen.dart';
import '../../features/scan3d/presentation/scan_screen.dart';
import '../../features/settings/presentation/permission_onboarding_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/spots/presentation/quick_pin_screen.dart';
import '../../features/spots/presentation/spot_detail_screen.dart';
import '../../features/storage/presentation/storage_screen.dart';
import '../../features/viewer/presentation/viewer_screen.dart';
import '../../features/walk/presentation/walk_screen.dart';
import '../services/permission_service.dart';

/// Route paths used across the app.
abstract final class AppRoutes {
  static const map = '/';
  static const walk = '/walk';
  static const quickPin = '/pin';
  static const spotDetail = '/spot/:id';
  static const scan = '/scan';
  static const viewer = '/viewer/:spotId';
  static const storage = '/storage';
  static const settings = '/settings';
  static const onboarding = '/onboarding';

  static String spot(String id) => '/spot/$id';
  static String viewerFor(String spotId) => '/viewer/$spotId';
}

/// Provides the app's [GoRouter].
///
/// Redirects to the onboarding screen while required permissions are missing.
/// While the permission check is loading no redirect happens, and the router
/// re-evaluates once the result arrives. Tests can override
/// [requiredPermissionsGrantedProvider] to control the outcome.
final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(requiredPermissionsGrantedProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: AppRoutes.map,
    refreshListenable: refresh,
    redirect: (context, state) {
      final granted = ref.read(requiredPermissionsGrantedProvider);
      final onOnboarding = state.matchedLocation == AppRoutes.onboarding;
      if (granted.isLoading || !granted.hasValue) return null;
      if (granted.requireValue) {
        return onOnboarding ? AppRoutes.map : null;
      }
      return onOnboarding ? null : AppRoutes.onboarding;
    },
    routes: [
      GoRoute(path: AppRoutes.map, builder: (_, _) => const MapScreen()),
      GoRoute(path: AppRoutes.walk, builder: (_, _) => const WalkScreen()),
      GoRoute(
        path: AppRoutes.quickPin,
        builder: (_, _) => const QuickPinScreen(),
      ),
      GoRoute(
        path: AppRoutes.spotDetail,
        builder: (_, state) =>
            SpotDetailScreen(id: state.pathParameters['id']!),
      ),
      GoRoute(path: AppRoutes.scan, builder: (_, _) => const ScanScreen()),
      GoRoute(
        path: AppRoutes.viewer,
        builder: (_, state) =>
            ViewerScreen(spotId: state.pathParameters['spotId']!),
      ),
      GoRoute(
        path: AppRoutes.storage,
        builder: (_, _) => const StorageScreen(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (_, _) => const SettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (_, _) => const PermissionOnboardingScreen(),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
