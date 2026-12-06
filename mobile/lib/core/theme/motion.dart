/// Motion budget for continuous animations (AESTHETIC.md section 6).
///
/// Continuous animations (background drift, LED pulse, visualizer idle
/// breathing) run only while all of these hold:
/// - `MediaQuery.disableAnimations` is false,
/// - the app lifecycle is [AppLifecycleState.resumed] (or not yet known),
/// - the subtree is not muted by [TickerMode] (e.g. an offstage route),
/// - no [AeroMotion] ancestor has `enabled: false`,
/// - [aeroMotionEnabledProvider] is true when a `ProviderScope` is present.
///
/// Build continuous animations with [AeroRepeatingAnimation] (widget) or
/// [AeroRepeatingAnimationMixin] (for custom `State` classes). When motion is
/// off they stop their controller and hold a static rest value, so
/// `pumpAndSettle` completes.
///
/// Disabling motion in tests:
/// ```dart
/// // With Riverpod (e.g. a whole screen or the app):
/// ProviderScope(
///   overrides: [aeroMotionEnabledProvider.overrideWithValue(false)],
///   child: const AsfApp(),
/// );
/// // Without Riverpod (a single component):
/// const AeroMotion(enabled: false, child: MyAnimatedWidget());
/// ```
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

bool _lifecycleAllowsMotion(AppLifecycleState? state) =>
    state == null || state == AppLifecycleState.resumed;

/// App-wide motion switch: true while the app lifecycle is resumed.
///
/// Recomputes on every lifecycle change. Override with
/// `aeroMotionEnabledProvider.overrideWithValue(false)` to turn all
/// continuous animations off (tests, or a future reduced-motion setting).
/// It does not know about `MediaQuery`; use [AeroMotion.of] or the
/// repeating-animation helpers in widgets, which combine both.
final Provider<bool> aeroMotionEnabledProvider = Provider<bool>((ref) {
  final listener = AppLifecycleListener(
    onStateChange: (_) => ref.invalidateSelf(),
  );
  ref.onDispose(listener.dispose);
  return _lifecycleAllowsMotion(WidgetsBinding.instance.lifecycleState);
});

/// Turns continuous motion off for a subtree with `enabled: false`.
///
/// `enabled: true` never forces motion on: the other motion budget signals
/// still apply. Use it in component tests that have no `ProviderScope`, or to
/// freeze decorative motion under a specific subtree.
class AeroMotion extends InheritedWidget {
  const AeroMotion({super.key, required this.enabled, required super.child});

  /// False turns continuous motion off for [child].
  final bool enabled;

  /// Whether continuous motion is currently allowed at [context].
  ///
  /// Rebuilds the caller when the [AeroMotion] ancestor, `MediaQuery`
  /// animation setting or [TickerMode] changes. The provider and lifecycle
  /// parts are read as a snapshot, so use it for one-shot decisions (e.g.
  /// skipping an intro). For continuous animations use
  /// [AeroRepeatingAnimation] or [AeroRepeatingAnimationMixin], which also
  /// react to lifecycle and provider changes.
  static bool of(BuildContext context) {
    if (!_contextAllowsMotion(context)) return false;
    final container = _containerOf(context);
    if (container != null) return container.read(aeroMotionEnabledProvider);
    return _lifecycleAllowsMotion(WidgetsBinding.instance.lifecycleState);
  }

  @override
  bool updateShouldNotify(AeroMotion oldWidget) => enabled != oldWidget.enabled;
}

bool _contextAllowsMotion(BuildContext context) {
  final override = context.dependOnInheritedWidgetOfExactType<AeroMotion>();
  if (override != null && !override.enabled) return false;
  if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return false;
  return TickerMode.valuesOf(context).enabled;
}

/// Nearest Riverpod container, or null when there is no `ProviderScope`
/// (component tests may pump widgets without one).
ProviderContainer? _containerOf(BuildContext context) {
  if (context.findAncestorWidgetOfExactType<UncontrolledProviderScope>() ==
      null) {
    return null;
  }
  return ProviderScope.containerOf(context);
}

/// Runs [motionController] as a repeating animation only while the motion
/// budget allows it; otherwise stops it at [motionRestValue].
///
/// Mix into a `State` after a ticker provider mixin:
/// ```dart
/// class _PulseState extends State<Pulse>
///     with SingleTickerProviderStateMixin, AeroRepeatingAnimationMixin<Pulse> {
///   @override
///   Duration get motionDuration => AsfDurations.pulse;
///   @override
///   bool get motionReverse => true;
///   @override
///   bool get motionWanted => widget.active; // optional per-widget gate
///
///   @override
///   Widget build(BuildContext context) => AnimatedBuilder(
///     animation: motionController,
///     builder: (context, _) => Opacity(opacity: motionController.value),
///   );
/// }
/// ```
/// Do not call `repeat`/`stop` on [motionController] yourself. The mixin
/// re-checks after `didUpdateWidget`; call [syncMotion] if [motionWanted]
/// depends on state changed elsewhere, and [restartMotion] after changing
/// the controller duration or [motionReverse].
mixin AeroRepeatingAnimationMixin<T extends StatefulWidget>
    on State<T>, TickerProvider {
  /// Controller driven by the motion budget; its value is 0..1.
  late final AnimationController motionController = AnimationController(
    vsync: this,
    duration: motionDuration,
    value: motionRestValue,
  );

  /// Length of one cycle (one direction when [motionReverse] is true).
  Duration get motionDuration;

  /// Whether the animation ping-pongs instead of restarting at 0.
  bool get motionReverse => false;

  /// Controller value held while motion is off.
  double get motionRestValue => 0;

  /// Per-widget gate, e.g. `widget.pulse`. Defaults to true.
  bool get motionWanted => true;

  /// Whether the animation is allowed to run right now.
  bool get motionEnabled =>
      motionWanted && _contextAllows && _providerAllows && _lifecycleAllows;

  AppLifecycleListener? _lifecycleListener;
  bool _lifecycleAllows = true;
  bool _contextAllows = false;
  bool _providerAllows = true;
  ProviderContainer? _container;
  ProviderSubscription<bool>? _subscription;

  @override
  void initState() {
    super.initState();
    _lifecycleAllows = _lifecycleAllowsMotion(
      WidgetsBinding.instance.lifecycleState,
    );
    _lifecycleListener = AppLifecycleListener(
      onStateChange: (state) {
        _lifecycleAllows = _lifecycleAllowsMotion(state);
        syncMotion();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _contextAllows = _contextAllowsMotion(context);
    final container = _containerOf(context);
    if (!identical(container, _container)) {
      _subscription?.close();
      _subscription = null;
      _container = container;
      _providerAllows = true;
      if (container != null) {
        _subscription = container.listen<bool>(aeroMotionEnabledProvider, (
          _,
          enabled,
        ) {
          _providerAllows = enabled;
          syncMotion();
        });
        _providerAllows = _subscription!.read();
      }
    }
    syncMotion();
  }

  @override
  void didUpdateWidget(T oldWidget) {
    super.didUpdateWidget(oldWidget);
    syncMotion();
  }

  /// Starts or stops [motionController] to match [motionEnabled].
  void syncMotion() {
    if (motionEnabled) {
      if (!motionController.isAnimating) {
        motionController.repeat(reverse: motionReverse);
      }
    } else {
      if (motionController.isAnimating) motionController.stop();
      if (motionController.value != motionRestValue) {
        motionController.value = motionRestValue;
      }
    }
  }

  /// Applies a new [motionDuration] or [motionReverse] to a running cycle.
  void restartMotion() {
    motionController
      ..stop()
      ..duration = motionDuration;
    syncMotion();
  }

  @override
  void dispose() {
    _subscription?.close();
    _lifecycleListener?.dispose();
    motionController.dispose();
    super.dispose();
  }
}

/// Builds [builder] with a repeating 0..1 value that runs only while the
/// motion budget allows it; otherwise the value stays at [restValue].
///
/// ```dart
/// AeroRepeatingAnimation(
///   duration: AsfDurations.pulse,
///   reverse: true,
///   curve: Curves.easeInOut,
///   builder: (context, t, child) => Opacity(opacity: 0.4 + 0.6 * t, child: child),
///   child: const StatusLed(),
/// )
/// ```
class AeroRepeatingAnimation extends StatefulWidget {
  const AeroRepeatingAnimation({
    super.key,
    required this.duration,
    required this.builder,
    this.reverse = false,
    this.restValue = 0,
    this.curve = Curves.linear,
    this.enabled = true,
    this.child,
  });

  /// Length of one cycle (one direction when [reverse] is true).
  final Duration duration;

  /// Receives the curved value (0..1) and [child].
  final ValueWidgetBuilder<double> builder;

  /// Ping-pong instead of restarting at 0.
  final bool reverse;

  /// Value (before [curve]) held while motion is off.
  final double restValue;

  /// Applied to the raw controller value before [builder].
  final Curve curve;

  /// Per-widget gate; false holds [restValue].
  final bool enabled;

  /// Optional subtree passed through to [builder] without rebuilding.
  final Widget? child;

  @override
  State<AeroRepeatingAnimation> createState() => _AeroRepeatingAnimationState();
}

class _AeroRepeatingAnimationState extends State<AeroRepeatingAnimation>
    with
        SingleTickerProviderStateMixin,
        AeroRepeatingAnimationMixin<AeroRepeatingAnimation> {
  @override
  Duration get motionDuration => widget.duration;

  @override
  bool get motionReverse => widget.reverse;

  @override
  double get motionRestValue => widget.restValue;

  @override
  bool get motionWanted => widget.enabled;

  @override
  void didUpdateWidget(AeroRepeatingAnimation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration ||
        oldWidget.reverse != widget.reverse) {
      restartMotion();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: motionController,
      builder: (context, child) => widget.builder(
        context,
        widget.curve.transform(motionController.value),
        child,
      ),
      child: widget.child,
    );
  }
}
