import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Keep viewport scrolling on touch and trackpad. Mouse dragging is reserved
/// for editor gestures such as moving notes and measures; wheel scrolling
/// remains available for navigating the score.
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => <PointerDeviceKind>{
    ...super.dragDevices,
    PointerDeviceKind.trackpad,
  };
}
