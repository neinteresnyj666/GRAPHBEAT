import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';

/// Shared key definitions used by both command handlers and learning content.
abstract final class StudioCommands {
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
    'removePreview': LogicalKeyboardKey.keyQ,
    'rest': LogicalKeyboardKey.keyR,
    'dot': LogicalKeyboardKey.keyD,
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
  static SingleActivator binding(String id, {bool meta = false}) =>
      SingleActivator(
        keys[id]!,
        control: modified.contains(id) && !meta,
        meta: modified.contains(id) && meta,
        shift: id == 'redo',
      );
  static String label(String id, {bool? apple}) {
    final key = keys[id];
    if (key == null) return id;
    final mac =
        apple ??
        (defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final name = switch (id) {
      'play' => 'Space',
      'delete' => mac ? '⌫' : 'Del',
      'previousMeasure' => 'Page Up',
      'nextMeasure' => 'Page Down',
      _ => key.keyLabel,
    };
    return '${modified.contains(id) ? (mac ? '⌘' : 'Ctrl+') : ''}${id == 'redo' ? (mac ? '⇧' : 'Shift+') : ''}$name';
  }

  static String expand(String text) =>
      text.replaceAllMapped(RegExp(r'\{\{(\w+)\}\}'), (m) => label(m[1]!));
}
