import 'package:flutter/material.dart';

/// One motion policy for tools and the retained Home/editor surfaces.
abstract final class StudioModeMotion {
  static const enter = Duration(milliseconds: 240);
  static const leave = Duration(milliseconds: 180);
}

/// Animate only composited opacity/transform; the screen is a stable child.
class StudioModeTransition extends StatelessWidget {
  const StudioModeTransition({
    super.key,
    required this.animation,
    required this.child,
  });

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return FadeTransition(
      opacity: animation.drive(CurveTween(curve: Curves.easeOutQuad)),
      child: ScaleTransition(
        alignment: Alignment.center,
        scale: animation
            .drive(CurveTween(curve: Curves.easeOutCubic))
            .drive(Tween<double>(begin: .975, end: 1)),
        child: RepaintBoundary(child: child),
      ),
    );
  }
}

PageRouteBuilder<T> studioModeRoute<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  final reduced = MediaQuery.disableAnimationsOf(context);
  return PageRouteBuilder<T>(
    allowSnapshotting: false,
    transitionDuration: reduced ? Duration.zero : StudioModeMotion.enter,
    reverseTransitionDuration: reduced ? Duration.zero : StudioModeMotion.leave,
    pageBuilder: (context, _, _) => Builder(builder: builder),
    transitionsBuilder: (_, animation, _, child) =>
        _StudioRouteReveal(routeAnimation: animation, child: child),
  );
}

/// A route's controller starts before its first layout. Keep the visual clock
/// separate so a heavy first frame cannot skip most of the incoming fade.
class _StudioRouteReveal extends StatefulWidget {
  const _StudioRouteReveal({required this.routeAnimation, required this.child});
  final Animation<double> routeAnimation;
  final Widget child;

  @override
  State<_StudioRouteReveal> createState() => _StudioRouteRevealState();
}

class _StudioRouteRevealState extends State<_StudioRouteReveal> {
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    widget.routeAnimation.addStatusListener(_onStatus);
    _visible = widget.routeAnimation.status != AnimationStatus.reverse;
  }

  @override
  void didUpdateWidget(_StudioRouteReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.routeAnimation != widget.routeAnimation) {
      oldWidget.routeAnimation.removeStatusListener(_onStatus);
      widget.routeAnimation.addStatusListener(_onStatus);
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.reverse && _visible) {
      setState(() => _visible = false);
    } else if (status == AnimationStatus.forward && !_visible) {
      setState(() => _visible = true);
    }
  }

  @override
  void dispose() {
    widget.routeAnimation.removeStatusListener(_onStatus);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StudioSurfaceTransition(
    visible: _visible,
    animateFirstShow: true,
    child: widget.child,
  );
}

/// Keeps the editor mounted, but hides inactive surfaces after their fade ends.
/// The Home tree can be released while its image stays in Flutter's image cache.
class StudioSurfaceTransition extends StatefulWidget {
  const StudioSurfaceTransition({
    super.key,
    required this.visible,
    required this.child,
    this.maintainState = true,
    this.animateFirstShow = false,
  });

  final bool visible;
  final bool maintainState;
  final bool animateFirstShow;
  final Widget child;

  @override
  State<StudioSurfaceTransition> createState() =>
      _StudioSurfaceTransitionState();
}

class _StudioSurfaceTransitionState extends State<StudioSurfaceTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: StudioModeMotion.enter,
    reverseDuration: StudioModeMotion.leave,
    value: widget.visible && !widget.animateFirstShow ? 1 : 0,
  );
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    // Let a newly created editor lay out once before starting its entrance.
    if (widget.visible && widget.animateFirstShow) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.visible) _setTarget();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced) _controller.value = widget.visible ? 1 : 0;
  }

  @override
  void didUpdateWidget(StudioSurfaceTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visible != widget.visible) _setTarget();
  }

  void _setTarget() {
    if (_reduced) {
      _controller.value = widget.visible ? 1 : 0;
    } else if (widget.visible) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) {
      final hidden = !widget.visible && _controller.isDismissed;
      return Offstage(
        offstage: hidden,
        child: ExcludeFocus(
          excluding: !widget.visible,
          child: IgnorePointer(
            ignoring: !widget.visible,
            child: TickerMode(
              enabled: widget.visible,
              child: hidden && !widget.maintainState
                  ? const SizedBox.shrink()
                  : StudioModeTransition(
                      animation: _controller,
                      child: widget.child,
                    ),
            ),
          ),
        ),
      );
    },
  );
}
