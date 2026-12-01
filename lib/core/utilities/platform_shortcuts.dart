import 'studio_commands.dart';

import 'package:flutter/foundation.dart';

/// Platform-correct shortcut labels. This affects presentation only; both
/// Control and Meta combinations are always registered so a shared keyboard
/// can drive the editor on every desktop platform.
abstract final class PlatformShortcuts {
  static bool get isApple =>
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.iOS;

  static String get undo => StudioCommands.label('undo');
  static String get redo => StudioCommands.label('redo');
  static String get delete => StudioCommands.label('delete');
  static String get copy => StudioCommands.label('copy');
  static String get cut => StudioCommands.label('cut');
  static String get paste => StudioCommands.label('paste');
  static String get deselect => 'Esc';
}
