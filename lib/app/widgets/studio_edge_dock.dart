import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/widgets/menu_activity.dart';
import '../studio_navigation.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'studio_mode_icon.dart';

/// A composited overlay: opening it never changes the working canvas geometry.
class StudioEdgeDock extends StatefulWidget {
  const StudioEdgeDock({
    super.key,
    required this.current,
    required this.onSelected,
  });
  final StudioSurface current;
  final ValueChanged<StudioSurface> onSelected;

  static bool isAvailableOn(StudioSurface surface) =>
      surface != StudioSurface.home;

  @override
  State<StudioEdgeDock> createState() => _StudioEdgeDockState();
}

class _StudioEdgeDockState extends State<StudioEdgeDock>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );
  Timer? _delay;
  bool _open = false;
  bool _blocked = false;
  final _panelBounds = GlobalKey();

  void _observePointer(Offset position) {
    if (!_open || _blocked) return;
    final box = _panelBounds.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final topLeft = box.localToGlobal(Offset.zero);
    final bottomRight = box.localToGlobal(box.size.bottomRight(Offset.zero));
    // Extend the panel's hover corridor to the right, including the browser
    // border. A window-exit event carries the last known page position; keep
    // the dock there until a page enter/hover proves a left/top/bottom return.
    if (position.dx >= topLeft.dx &&
        position.dy >= topLeft.dy &&
        position.dy <= bottomRight.dy) {
      _delay?.cancel();
    } else {
      _leave();
    }
  }

  void _enter() {
    _delay?.cancel();
    if (_blocked) return;
    _setOpen(true);
  }

  void _leave() {
    if (_delay?.isActive ?? false) return;
    _delay = Timer(const Duration(milliseconds: 400), () {
      if (mounted) _setOpen(false);
    });
  }

  void _setOpen(bool value) {
    _delay?.cancel();
    if (_open == value) return;
    setState(() => _open = value);
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.value = value ? 1 : 0;
    } else if (value) {
      _motion.forward();
    } else {
      _motion.reverse();
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final routeActive = ModalRoute.isCurrentOf(context) ?? true;
    final palette = context.studio;
    return ValueListenableBuilder<int>(
      valueListenable: MenuActivity.count,
      builder: (context, menus, _) {
        _blocked = !routeActive || menus > 0;
        if (_blocked) _delay?.cancel();
        // A modal also suppresses a dock which was already visible. Its
        // animation clock is reset after build, never inside a render callback.
        if (_blocked && _open) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _blocked) _setOpen(false);
          });
        }
        return MouseRegion(
          opaque: false,
          hitTestBehavior: HitTestBehavior.translucent,
          onEnter: (event) => _observePointer(event.position),
          onHover: (event) => _observePointer(event.position),
          onExit: (event) => _observePointer(event.position),
          child: Stack(
            children: [
              if (!_blocked)
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  width: 8,
                  child: MouseRegion(
                    key: const ValueKey('studio-dock-edge'),
                    opaque: true,
                    onEnter: (_) => _enter(),
                    child: const SizedBox.expand(),
                  ),
                ),
              Positioned(
                right: 0,
                top: 8,
                bottom: 8,
                width: 76,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: IgnorePointer(
                    ignoring: !_open || _blocked,
                    child: ExcludeFocus(
                      excluding: !_open || _blocked,
                      child: FadeTransition(
                        opacity: _motion,
                        child: SlideTransition(
                          position: _motion
                              .drive(CurveTween(curve: Curves.easeOutCubic))
                              .drive(
                                Tween(
                                  begin: const Offset(.24, 0),
                                  end: Offset.zero,
                                ),
                              ),
                          child: MouseRegion(
                            onEnter: (_) => _enter(),
                            onExit: (event) => _observePointer(event.position),
                            child: Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: RepaintBoundary(
                                child: KeyedSubtree(
                                  key: _panelBounds,
                                  child: Material(
                                    key: const ValueKey('studio-dock-panel'),
                                    color: palette.surface,
                                    elevation: 6,
                                    shadowColor: Colors.black.withValues(
                                      alpha: .22,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                      side: BorderSide(
                                        color: palette.borderStrong,
                                      ),
                                    ),
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxHeight:
                                            MediaQuery.sizeOf(context).height -
                                            16,
                                      ),
                                      child: SingleChildScrollView(
                                        child: Padding(
                                          padding: const EdgeInsets.all(7),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              for (final surface
                                                  in StudioSurface.values)
                                                _destination(surface, palette),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _destination(StudioSurface surface, StudioPalette palette) {
    final label = switch (surface) {
      StudioSurface.home => 'Home',
      StudioSurface.editor => 'Editor',
      StudioSurface.metronome => 'Metronome',
      StudioSurface.rhythmTrainer => 'Rhythm Trainer',
      StudioSurface.practice => 'Practice Mode',
      StudioSurface.rudiments => 'Rudiments',
    };
    final index = switch (surface) {
      StudioSurface.editor => 0,
      StudioSurface.metronome => 1,
      StudioSurface.rhythmTrainer => 2,
      StudioSurface.practice => 3,
      _ => null,
    };
    final selected = widget.current == surface;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: _DockHint(
        label: label,
        enabled: _open && !_blocked,
        child: Semantics(
          label: label,
          button: true,
          selected: selected,
          child: SizedBox(
            width: 46,
            height: 46,
            child: InkWell(
              key: ValueKey('studio-dock-${surface.name}'),
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                _setOpen(false);
                widget.onSelected(surface);
              },
              child: Ink(
                decoration: BoxDecoration(
                  color: selected
                      ? palette.surfaceInteractive
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: index == null
                      ? Icon(
                          surface == StudioSurface.home
                              ? Icons.home_outlined
                              : Icons.queue_music_rounded,
                          size: 25,
                          color: palette.textSecondary,
                        )
                      : SizedBox(
                          width: 32,
                          height: 32,
                          child: StudioModeIcon(
                            index: index,
                            color: palette.textSecondary,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Follows its button through the reveal without being clipped by the dock's
/// compact-height scroll viewport. The tooltip itself never captures a pointer.
class _DockHint extends StatefulWidget {
  const _DockHint({
    required this.label,
    required this.enabled,
    required this.child,
  });
  final String label;
  final bool enabled;
  final Widget child;
  @override
  State<_DockHint> createState() => _DockHintState();
}

class _DockHintState extends State<_DockHint> {
  final _portal = OverlayPortalController();
  final _link = LayerLink();
  @override
  void didUpdateWidget(_DockHint oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _portal.isShowing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !widget.enabled) _portal.hide();
      });
    }
  }

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: _portal,
    overlayChildBuilder: (context) => Positioned(
      left: 0,
      top: 0,
      child: CompositedTransformFollower(
        link: _link,
        showWhenUnlinked: false,
        targetAnchor: Alignment.centerLeft,
        followerAnchor: Alignment.centerRight,
        offset: const Offset(-12, 0),
        child: IgnorePointer(
          child: Material(
            color: context.studio.surfaceElevated,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(7),
              side: BorderSide(color: context.studio.borderStrong),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(widget.label, style: const TextStyle(fontSize: 12)),
            ),
          ),
        ),
      ),
    ),
    child: CompositedTransformTarget(
      link: _link,
      child: MouseRegion(
        onEnter: (_) {
          if (widget.enabled) _portal.show();
        },
        onExit: (_) => _portal.hide(),
        child: widget.child,
      ),
    ),
  );
}
