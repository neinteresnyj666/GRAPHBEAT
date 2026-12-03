import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Observes magnification without joining the gesture arena used by scrolling.
class TrackpadPinch extends StatefulWidget {
  const TrackpadPinch({
    super.key,
    required this.enabled,
    required this.onZoom,
    required this.child,
  });

  final bool enabled;
  final void Function(Offset position, double factor, bool first) onZoom;
  final Widget child;

  @override
  State<TrackpadPinch> createState() => _TrackpadPinchState();
}

class _TrackpadPinchState extends State<TrackpadPinch> {
  double _previousScale = 1;
  bool _zooming = false;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerPanZoomStart: (_) {
      _previousScale = 1;
      _zooming = false;
    },
    onPointerPanZoomUpdate: (event) {
      if (!widget.enabled ||
          event.kind != PointerDeviceKind.trackpad ||
          ModalRoute.isCurrentOf(context) == false ||
          !event.scale.isFinite ||
          event.scale <= 0) {
        return;
      }
      final first = !_zooming;
      if (first && (event.scale - 1).abs() < .015) return;
      final factor = event.scale / _previousScale;
      _previousScale = event.scale;
      _zooming = true;
      if ((factor - 1).abs() > .0001) {
        widget.onZoom(event.position, factor, first);
      }
    },
    child: widget.child,
  );
}
