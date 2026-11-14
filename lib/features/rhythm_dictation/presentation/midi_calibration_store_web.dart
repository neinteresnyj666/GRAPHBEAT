import 'package:web/web.dart' as web;

final class MidiCalibrationStore {
  static const String _key = 'ostinato.rhythmDictation.midiOffsetMs';

  int loadOffsetMilliseconds() {
    try {
      final int? value = int.tryParse(
        web.window.localStorage.getItem(_key) ?? '',
      );
      return value?.clamp(-250, 250).toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  void saveOffsetMilliseconds(int value) {
    try {
      web.window.localStorage.setItem(_key, '$value');
    } catch (_) {
      // Private browsing or storage policy may disable localStorage.
    }
  }
}
