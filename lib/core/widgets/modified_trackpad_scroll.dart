import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Routes modified trackpad gestures to editor commands before scrollables.
class ModifiedTrackpadScroll extends StatelessWidget {
  const ModifiedTrackpadScroll({
    super.key,
    required this.canStart,
    required this.onStart,
    required this.onUpdate,
    required this.child,
  });

  final bool Function(Offset) canStart;
  final VoidCallback onStart;
  final void Function(Offset position, double delta) onUpdate;
  final Widget child;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    gestures: {
      _ModifiedTrackpadRecognizer:
          GestureRecognizerFactoryWithHandlers<_ModifiedTrackpadRecognizer>(
            _ModifiedTrackpadRecognizer.new,
            (recognizer) {
              recognizer.canStart = (position) =>
                  ModalRoute.isCurrentOf(context) != false &&
                  canStart(position);
              recognizer.onStart = (_) => onStart();
              recognizer.onUpdate = (details) {
                final delta = details.delta;
                if (delta.dy.abs() >= delta.dx.abs()) {
                  onUpdate(recognizer.origin, delta.dy);
                }
              };
            },
          ),
    },
    child: child,
  );
}

class _ModifiedTrackpadRecognizer extends PanGestureRecognizer {
  _ModifiedTrackpadRecognizer()
    : super(supportedDevices: const {PointerDeviceKind.trackpad});

  late bool Function(Offset) canStart;
  Offset origin = Offset.zero;

  @override
  void addAllowedPointerPanZoom(PointerPanZoomStartEvent event) {
    if (!canStart(event.position)) return;
    origin = event.position;
    super.addAllowedPointerPanZoom(event);
    resolve(GestureDisposition.accepted);
  }
}
