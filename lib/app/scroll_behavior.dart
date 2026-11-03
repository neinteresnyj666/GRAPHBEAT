import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Enable mouse dragging for the score viewport. Flutter's default desktop
/// behavior requires a trackpad or scrollbar for horizontal scrolling; a
/// notation grid should also respond to a direct mouse drag.
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => <PointerDeviceKind>{
    ...super.dragDevices,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
  };
}
