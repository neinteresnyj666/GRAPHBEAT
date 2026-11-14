List<String> sessionKeys() => const [];
String? readSessionValue(String key) => null;
void writeSessionValue(String key, String value) {}
void removeSessionValue(String key) {}

({void Function(bool) guard, void Function() dispose}) listenForSessionExit(
  void Function() flush,
) => (guard: (_) {}, dispose: () {});
