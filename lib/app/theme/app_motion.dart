import 'package:flutter/material.dart';

/// Shared motion tokens for Taskly, keeping frequent UI feedback snappy
/// (< 200ms) with strong ease-out curves and respecting reduced motion.
abstract final class AppMotion {
  /// Strong ease-out for entrances, state toggles and route transitions.
  static const Curve easeOut = Cubic(0.23, 1, 0.32, 1);

  /// Strong ease-in-out for on-screen movement.
  static const Curve easeInOut = Cubic(0.77, 0, 0.175, 1);

  /// Smooth deceleration curve for sheets and drawers.
  static const Curve easeDrawer = Cubic(0.32, 0.72, 0, 1);

  /// Button press, hover, state toggles, drag-target highlights.
  static const Duration fast = Duration(milliseconds: 120);

  /// Route transitions and small popovers.
  static const Duration normal = Duration(milliseconds: 160);

  /// Bottom sheets and modal transitions.
  static const Duration sheet = Duration(milliseconds: 220);

  /// Returns [Duration.zero] when the platform requests reduced motion.
  static Duration of(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}

/// Fast, quiet route transition (160ms strong ease-out fade + 0.985→1.0 scale)
/// for desktop and web, replacing Material's slower 300ms zoom transition.
/// Drops scale when reduced motion is enabled.
class StudioPageTransitionsBuilder extends PageTransitionsBuilder {
  const StudioPageTransitionsBuilder();

  @override
  Duration get transitionDuration => AppMotion.normal;

  @override
  Duration get reverseTransitionDuration => AppMotion.fast;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _StudioPageTransition(animation: animation, child: child);
  }
}

class _StudioPageTransition extends StatefulWidget {
  const _StudioPageTransition({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  State<_StudioPageTransition> createState() => _StudioPageTransitionState();
}

class _StudioPageTransitionState extends State<_StudioPageTransition> {
  static final _scaleTween = Tween<double>(begin: 0.985, end: 1.0);

  late CurvedAnimation _curved;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _initAnimation();
  }

  @override
  void didUpdateWidget(_StudioPageTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      _curved.dispose();
      _initAnimation();
    }
  }

  void _initAnimation() {
    _curved = CurvedAnimation(
      parent: widget.animation,
      curve: AppMotion.easeOut,
      // On reverse the parent runs 1→0; flipping keeps dismissal ease-out.
      reverseCurve: AppMotion.easeOut.flipped,
    );
    _scale = _scaleTween.animate(_curved);
  }

  @override
  void dispose() {
    _curved.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return FadeTransition(opacity: _curved, child: widget.child);
    }
    return FadeTransition(
      opacity: _curved,
      child: ScaleTransition(scale: _scale, child: widget.child),
    );
  }
}
