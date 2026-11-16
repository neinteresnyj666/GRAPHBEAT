import 'package:flutter/widgets.dart';

/// Scrolls a rail while a drag is held near its visible left or right edge.
class HorizontalDragScroll {
  EdgeDraggingAutoScroller? _scroller;

  void update(BuildContext context, Offset pointer) {
    final scrollable = Scrollable.maybeOf(context, axis: Axis.horizontal);
    if (scrollable == null || !scrollable.mounted) return;
    final box = scrollable.context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final local = box.globalToLocal(pointer);
    if (local.dy < -20 ||
        local.dy > box.size.height + 20 ||
        local.dx < -20 ||
        local.dx > box.size.width + 20) {
      stop();
      return;
    }
    if (_scroller?.scrollable != scrollable) {
      stop();
      _scroller = EdgeDraggingAutoScroller(scrollable, velocityScalar: 16);
    }
    _scroller!.startAutoScrollIfNecessary(
      Rect.fromCenter(
        center: pointer,
        width: box.size.width.clamp(0.0, 56.0),
        height: 1,
      ),
    );
  }

  void stop() {
    _scroller?.stopAutoScroll();
    _scroller = null;
  }
}
