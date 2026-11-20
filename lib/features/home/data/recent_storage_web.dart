import 'package:web/web.dart' as web;

const _key = 'ostinato.recentProjects.v1';
String? readRecentHistory() {
  try {
    return web.window.localStorage.getItem(_key);
  } catch (_) {
    return null;
  }
}

void writeRecentHistory(String value) {
  try {
    web.window.localStorage.setItem(_key, value);
  } catch (_) {}
}
