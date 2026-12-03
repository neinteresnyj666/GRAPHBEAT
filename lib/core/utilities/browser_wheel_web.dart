import 'dart:js_interop';
import 'dart:ui';

import 'package:web/web.dart' as web;

import 'browser_wheel_event.dart';

void Function() listen(void Function(BrowserWheelEvent) handler) {
  final listener = ((web.Event raw) {
    if (!raw.isA<web.WheelEvent>()) return;
    final wheel = raw as web.WheelEvent;
    handler(
      BrowserWheelEvent(
        position: Offset(wheel.clientX.toDouble(), wheel.clientY.toDouble()),
        delta: wheel.deltaY != 0 ? wheel.deltaY : wheel.deltaX,
        horizontalDelta: wheel.deltaX,
        verticalDelta: wheel.deltaY,
        mode: wheel.deltaMode,
        alt: wheel.altKey,
        control: wheel.ctrlKey,
        meta: wheel.metaKey,
        shift: wheel.shiftKey,
        consume: () {
          wheel.preventDefault();
          wheel.stopImmediatePropagation();
        },
      ),
    );
  }).toJS;
  web.window.addEventListener(
    'wheel',
    listener,
    web.AddEventListenerOptions(capture: true, passive: false),
  );
  return () => web.window.removeEventListener('wheel', listener, true.toJS);
}
