import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Overlay menus do not push Navigator routes. Track their lifetime separately
/// so edge navigation cannot steal an interaction from an open menu.
abstract final class MenuActivity {
  static final count = ValueNotifier<int>(0);
  static int _count = 0;
  static void _publish() {
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback(
        (_) => count.value = _count,
      );
    } else {
      count.value = _count;
    }
  }

  static void opened() {
    _count++;
    _publish();
  }

  static void closed() {
    if (_count > 0) {
      _count--;
      _publish();
    }
  }
}

class MenuActivityLease {
  bool _open = false;
  void open() {
    if (_open) return;
    _open = true;
    MenuActivity.opened();
  }

  void close() {
    if (!_open) return;
    _open = false;
    MenuActivity.closed();
  }
}
