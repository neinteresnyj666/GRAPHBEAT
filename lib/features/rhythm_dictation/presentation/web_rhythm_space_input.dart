import 'dart:js_interop';

import 'package:web/web.dart' as web;

typedef SpaceInputHandler = bool Function(double performanceTimeMs);

/// Captures Space directly from the browser before Flutter's frame-based
/// keyboard dispatch, preserving the original high-resolution event time.
final class WebRhythmSpaceInput {
  JSFunction? _listener;

  void listen(
    SpaceInputHandler handler,
    bool Function() enabled,
    bool Function() consumeSpace,
  ) {
    dispose();
    final JSFunction listener = ((web.Event rawEvent) {
      final web.KeyboardEvent event = rawEvent as web.KeyboardEvent;
      if (event.code != 'Space' || event.isComposing) return;
      if (!enabled() || event.composedPath().toDart.any(_isTextEntryTarget)) {
        return;
      }
      final accepted = !event.repeat && handler(event.timeStamp);
      if (accepted || consumeSpace()) {
        event.preventDefault();
        event.stopImmediatePropagation();
      }
    }).toJS;
    _listener = listener;
    web.window.addEventListener('keydown', listener, true.toJS);
  }

  bool _isTextEntryTarget(JSAny? target) {
    if (target == null) return false;
    try {
      final web.HTMLElement element = target as web.HTMLElement;
      final String tag = element.tagName.toUpperCase();
      return element.isContentEditable ||
          tag == 'INPUT' ||
          tag == 'TEXTAREA' ||
          tag == 'SELECT';
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    final JSFunction? listener = _listener;
    _listener = null;
    if (listener != null) {
      web.window.removeEventListener('keydown', listener, true.toJS);
    }
  }
}
