import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router/app_router.dart';
import 'core/theme/asf_theme.dart';
import 'features/splash/splash_intro.dart';

/// Root widget of the Acoustic Spot Finder app.
class AsfApp extends ConsumerWidget {
  const AsfApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Acoustic Spot Finder',
      theme: asfTheme(),
      routerConfig: ref.watch(appRouterProvider),
      // The intro plays once over the router; it is skipped when motion is
      // disabled.
      builder: (context, child) =>
          SplashIntro(child: child ?? const SizedBox.shrink()),
    );
  }
}
