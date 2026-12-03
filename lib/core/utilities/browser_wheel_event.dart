import 'dart:ui';

import 'studio_commands.dart';
import 'browser_wheel_stub.dart'
    if (dart.library.js_interop) 'browser_wheel_web.dart'
    as browser;

/// Browser wheel input is captured before Flutter or the browser can turn a
/// modified gesture into a different scroll or zoom operation.
final class BrowserWheelEvent {
  const BrowserWheelEvent({
    required this.position,
    required this.delta,
    this.horizontalDelta = 0,
    this.verticalDelta = 0,
    required this.mode,
    required this.alt,
    required this.control,
    this.meta = false,
    required this.shift,
    required this.consume,
  });

  final Offset position;
  final double delta;
  final double horizontalDelta, verticalDelta;
  final int mode;
  final bool alt, control, meta, shift;
  bool get primaryModifier => StudioCommands.usesCommand ? meta : control;
  bool get otherModifier => StudioCommands.usesCommand ? control : meta;
  final void Function() consume;

  double pixels(double viewportHeight) => switch (mode) {
    1 => delta * 16,
    2 => delta * viewportHeight,
    _ => delta,
  };

  static void Function() listen(void Function(BrowserWheelEvent) handler) =>
      browser.listen(handler);
}
