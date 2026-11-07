import 'package:flutter/foundation.dart';

/// Platform-correct shortcut labels. This affects presentation only; both
/// Control and Meta combinations are always registered so a shared keyboard
/// can drive the editor on every desktop platform.
abstract final class PlatformShortcuts {
  static bool get isApple =>
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.iOS;

  static String get undo => isApple ? '⌘Z' : 'Ctrl Z';
  static String get redo => isApple ? '⇧⌘Z' : 'Ctrl ⇧ Z';
  static String get delete => isApple ? '⌫' : 'Del';
  static String get copy => isApple ? '⌘C' : 'Ctrl C';
  static String get cut => isApple ? '⌘X' : 'Ctrl X';
  static String get paste => isApple ? '⌘V' : 'Ctrl V';
  static String get deselect => 'Esc';
}
