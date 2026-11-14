import 'dart:js_interop';

import 'package:web/web.dart' as web;

List<String> sessionKeys() {
  try {
    final storage = web.window.sessionStorage;
    return [
      for (var index = 0; index < storage.length; index++)
        if (storage.key(index) case final String key) key,
    ];
  } on Object {
    return const [];
  }
}

String? readSessionValue(String key) => web.window.sessionStorage.getItem(key);
void writeSessionValue(String key, String value) =>
    web.window.sessionStorage.setItem(key, value);
void removeSessionValue(String key) =>
    web.window.sessionStorage.removeItem(key);

({void Function(bool) guard, void Function() dispose}) listenForSessionExit(
  void Function() flush,
) {
  final JSFunction onHide = ((web.Event _) => flush()).toJS;
  final JSFunction onVisibility = ((web.Event _) {
    if (web.document.visibilityState == 'hidden') flush();
  }).toJS;
  final JSFunction onUnload = ((web.Event event) {
    flush();
    event.preventDefault();
    (event as web.BeforeUnloadEvent).returnValue = '';
  }).toJS;
  web.window.addEventListener('pagehide', onHide);
  web.document.addEventListener('visibilitychange', onVisibility);

  // Reload keeps session storage, but closing the browser tab discards it.
  var guarding = false;
  void guard(bool needsGuard) {
    if (needsGuard == guarding) return;
    guarding = needsGuard;
    if (guarding) {
      web.window.addEventListener('beforeunload', onUnload);
    } else {
      web.window.removeEventListener('beforeunload', onUnload);
    }
  }

  return (
    guard: guard,
    dispose: () {
      web.window.removeEventListener('pagehide', onHide);
      web.document.removeEventListener('visibilitychange', onVisibility);
      guard(false);
    },
  );
}
