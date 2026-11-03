/// Generates identifiers that remain unique across saves and length changes.
///
/// Notes are identified by value, so a collision would silently replace the
/// wrong musical event. The timestamp plus process-local sequence avoids that
/// without pulling in a UUID dependency.
abstract final class IdFactory {
  static int _sequence = 0;

  static String next(String prefix) {
    final String time = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    return '$prefix-$time-${_sequence++}';
  }
}
