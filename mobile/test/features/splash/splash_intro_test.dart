import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/app.dart';
import 'package:mobile/core/services/permission_service.dart';
import 'package:mobile/core/theme/motion.dart';
import 'package:mobile/core/theme/tokens.dart';
import 'package:mobile/features/map/presentation/map_screen.dart';
import 'package:mobile/features/splash/splash_intro.dart';

const _content = 'router content';

Widget _intro({bool motion = true, bool disableAnimations = false}) {
  return MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: AeroMotion(
        enabled: motion,
        child: const SplashIntro(child: Text(_content)),
      ),
    ),
  );
}

void main() {
  group('SplashIntro', () {
    testWidgets('shows the content immediately when motion is disabled', (
      tester,
    ) async {
      await tester.pumpWidget(_intro(motion: false));
      expect(find.text(_content), findsOneWidget);
      expect(find.byKey(SplashIntro.overlayKey), findsNothing);
    });

    testWidgets('is skipped when the platform disables animations', (
      tester,
    ) async {
      await tester.pumpWidget(_intro(disableAnimations: true));
      expect(find.text(_content), findsOneWidget);
      expect(find.byKey(SplashIntro.overlayKey), findsNothing);
    });

    testWidgets('shows the content only after the intro completes', (
      tester,
    ) async {
      await tester.pumpWidget(_intro());
      // First tick starts the intro clock.
      await tester.pump();
      expect(find.byKey(SplashIntro.overlayKey), findsOneWidget);
      expect(find.text(_content), findsNothing);

      await tester.pump(AsfDurations.intro * 0.5);
      expect(find.byKey(SplashIntro.overlayKey), findsOneWidget);
      expect(find.text(_content), findsNothing);

      await tester.pump(AsfDurations.intro * 0.5);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump();
      expect(find.byKey(SplashIntro.overlayKey), findsNothing);
      expect(find.text(_content), findsOneWidget);
    });

    for (final size in const [Size(320, 640), Size(640, 320)]) {
      testWidgets('lays out without overflow at $size', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: const TextScaler.linear(1.3),
            ),
            child: const Directionality(
              textDirection: TextDirection.ltr,
              child: SplashIntro(child: Text(_content)),
            ),
          ),
        );
        await tester.pump(AsfDurations.intro * 0.5);
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(_content), findsOneWidget);
      });
    }
  });

  group('AsfApp', () {
    Widget app({required bool motion}) => ProviderScope(
      overrides: [
        requiredPermissionsGrantedProvider.overrideWith((ref) async => true),
        aeroMotionEnabledProvider.overrideWithValue(motion),
      ],
      child: const AsfApp(),
    );

    testWidgets('shows the router immediately when motion is disabled', (
      tester,
    ) async {
      await tester.pumpWidget(app(motion: false));
      expect(find.byKey(SplashIntro.overlayKey), findsNothing);
      await tester.pumpAndSettle();
      expect(find.byType(MapScreen), findsOneWidget);
    });

    testWidgets('plays the intro once over the router at startup', (
      tester,
    ) async {
      await tester.pumpWidget(app(motion: true));
      expect(find.byKey(SplashIntro.overlayKey), findsOneWidget);
      await tester.pump(AsfDurations.intro);
      await tester.pumpAndSettle();
      expect(find.byKey(SplashIntro.overlayKey), findsNothing);
      expect(find.byType(MapScreen), findsOneWidget);
    });
  });
}
