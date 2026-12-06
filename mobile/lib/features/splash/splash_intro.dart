import 'package:material_ui/material_ui.dart';

import '../../core/theme/motion.dart';
import '../../core/theme/tokens.dart';

/// In-app intro shown once over the router at startup (AESTHETIC.md 7.F).
///
/// The brand mark fades and scales in over Obsidian Void, matching the
/// native splash, then the overlay fades out and [child] takes over. The
/// whole intro lasts [duration] (at most [AsfDurations.intro]).
///
/// [child] is built from the first frame, so startup work (routing,
/// permission checks) runs while the intro plays; it stays offstage until
/// the hand-over. When motion is disabled ([AeroMotion.of] is false, e.g.
/// `MediaQuery.disableAnimations` or `aeroMotionEnabledProvider` overridden
/// to false) the intro is skipped and [child] shows immediately.
class SplashIntro extends StatefulWidget {
  const SplashIntro({
    super.key,
    required this.child,
    this.duration = AsfDurations.intro,
  });

  /// Content revealed after the intro, typically the router.
  final Widget child;

  /// Total length of the intro.
  final Duration duration;

  /// Key of the intro overlay, present only while the intro plays.
  static const Key overlayKey = Key('splashIntroOverlay');

  /// Cut-out brand mark (transparent background) shared with the native
  /// splash.
  static const String brandMarkAsset = 'assets/images/asf_mark.png';

  @override
  State<SplashIntro> createState() => _SplashIntroState();
}

/// Fraction of the intro after which the overlay fades out and [child]
/// becomes visible underneath.
const double _handOverStart = 0.8;

class _SplashIntroState extends State<SplashIntro>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  late final Animation<double> _markOpacity = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.5, curve: Curves.easeOut),
  );

  late final Animation<double> _markScale = Tween<double>(begin: 0.85, end: 1)
      .animate(
        CurvedAnimation(
          parent: _controller,
          curve: const Interval(0, 0.6, curve: Curves.easeOutCubic),
        ),
      );

  late final Animation<double> _overlayOpacity = Tween<double>(begin: 1, end: 0)
      .animate(
        CurvedAnimation(
          parent: _controller,
          curve: const Interval(_handOverStart, 1, curve: Curves.easeIn),
        ),
      );

  bool _started = false;
  bool _revealed = false;
  bool _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!AeroMotion.of(context)) {
      _revealed = true;
      _done = true;
      return;
    }
    _controller
      ..addListener(_onTick)
      ..addStatusListener(_onStatus)
      ..forward();
  }

  void _onTick() {
    if (!_revealed && _controller.value >= _handOverStart) {
      setState(() => _revealed = true);
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      setState(() {
        _revealed = true;
        _done = true;
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(offstage: !_revealed, child: widget.child),
        if (!_done)
          FadeTransition(
            key: SplashIntro.overlayKey,
            opacity: _overlayOpacity,
            child: ColoredBox(
              color: AsfColors.obsidianVoid,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final side = (constraints.biggest.shortestSide * 0.45).clamp(
                    0.0,
                    240.0,
                  );
                  return Center(
                    child: FadeTransition(
                      opacity: _markOpacity,
                      child: ScaleTransition(
                        scale: _markScale,
                        child: Semantics(
                          label: 'Acoustic Spot Finder',
                          image: true,
                          child: Image.asset(
                            SplashIntro.brandMarkAsset,
                            width: side,
                            height: side,
                            fit: BoxFit.contain,
                            excludeFromSemantics: true,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}
