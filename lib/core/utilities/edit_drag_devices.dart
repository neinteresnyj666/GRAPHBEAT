import 'package:flutter/gestures.dart';

/// A trackpad click arrives as a mouse drag. Pan/zoom events from two fingers
/// belong to the scroll view and must not enter the editor's gesture arena.
const editDragDevices = {
  PointerDeviceKind.mouse,
  PointerDeviceKind.touch,
  PointerDeviceKind.stylus,
  PointerDeviceKind.invertedStylus,
  PointerDeviceKind.unknown,
};
