import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

/// Keeps Space inside the dictation screen and records one event per physical
/// press. Key-repeat and key-up are consumed but never treated as taps.
KeyEventResult handleRhythmSpaceKeyEvent({
  required KeyEvent event,
  required void Function() onSpaceDown,
}) {
  if (event.logicalKey != LogicalKeyboardKey.space) {
    return KeyEventResult.ignored;
  }
  if (event is KeyDownEvent) onSpaceDown();
  return KeyEventResult.handled;
}
