import 'dart:async';

import 'package:flutter/gestures.dart';

/// Detects a second confirmed score tap without delaying the first tap.
class ScoreDoubleTap<T extends Object> {
  T? _target;
  Offset? _position;
  Timer? _timeout;

  bool register(T target, Offset position) {
    final previous = _position;
    final matches =
        target == _target &&
        previous != null &&
        (position - previous).distance < kDoubleTapSlop;
    reset();
    if (!matches) {
      _target = target;
      _position = position;
      _timeout = Timer(kDoubleTapTimeout, reset);
    }
    return matches;
  }

  void reset() {
    _timeout?.cancel();
    _timeout = null;
    _target = null;
    _position = null;
  }
}
