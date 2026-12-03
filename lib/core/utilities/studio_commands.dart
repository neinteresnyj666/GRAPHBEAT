import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';

/// Shared key definitions used by both command handlers and learning content.
abstract final class StudioCommands {
  static bool get usesCommand =>
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.iOS;

  static bool primaryModifierPressed(HardwareKeyboard keyboard) =>
      usesCommand ? keyboard.isMetaPressed : keyboard.isControlPressed;

  static bool isPrimaryModifierKey(LogicalKeyboardKey key) => usesCommand
      ? key == LogicalKeyboardKey.metaLeft ||
            key == LogicalKeyboardKey.metaRight
      : key == LogicalKeyboardKey.controlLeft ||
            key == LogicalKeyboardKey.controlRight;

  static const keys = <String, LogicalKeyboardKey>{
    'save': LogicalKeyboardKey.keyS,
    'undo': LogicalKeyboardKey.keyZ,
    'redo': LogicalKeyboardKey.keyZ,
    'copy': LogicalKeyboardKey.keyC,
    'cut': LogicalKeyboardKey.keyX,
    'paste': LogicalKeyboardKey.keyV,
    'delete': LogicalKeyboardKey.delete,
    'play': LogicalKeyboardKey.space,
    'addMeasure': LogicalKeyboardKey.keyD,
    'previousMeasure': LogicalKeyboardKey.pageUp,
    'nextMeasure': LogicalKeyboardKey.pageDown,
    'insert': LogicalKeyboardKey.keyW,
    'rest': LogicalKeyboardKey.keyR,
    'dot': LogicalKeyboardKey.keyD,
    'strongAccent': LogicalKeyboardKey.keyA,
    'makeTriplet': LogicalKeyboardKey.keyT,
    'tie': LogicalKeyboardKey.keyT,
    'help': LogicalKeyboardKey.f1,
  };
  static const modified = {
    'save',
    'undo',
    'redo',
    'copy',
    'cut',
    'paste',
    'addMeasure',
  };
  static const shifted = {'redo', 'strongAccent', 'makeTriplet'};
  static SingleActivator binding(String id, {bool meta = false}) =>
      SingleActivator(
        keys[id]!,
        control: modified.contains(id) && !meta,
        meta: modified.contains(id) && meta,
        shift: shifted.contains(id),
      );
  static String label(String id, {bool? apple}) {
    final key = keys[id];
    if (key == null) return id;
    final mac = apple ?? usesCommand;
    final name = switch (id) {
      'play' => 'Space',
      'delete' => mac ? '⌫' : 'Del',
      'previousMeasure' => 'Page Up',
      'nextMeasure' => 'Page Down',
      _ => key.keyLabel,
    };
    return '${modified.contains(id) ? (mac ? '⌘' : 'Ctrl+') : ''}${shifted.contains(id) ? (mac ? '⇧' : 'Shift+') : ''}$name';
  }

  static String expand(String text) =>
      text.replaceAllMapped(RegExp(r'\{\{(\w+)\}\}'), (m) => label(m[1]!));
}
