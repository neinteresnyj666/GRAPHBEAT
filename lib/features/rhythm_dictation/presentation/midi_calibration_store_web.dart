import 'package:web/web.dart' as web;

final class MidiCalibrationStore {
  static const String _key = 'ostinato.rhythmDictation.midiOffsetMs';

  int loadOffsetMilliseconds({String? deviceId}) {
    try {
      final int? value = int.tryParse(
        web.window.localStorage.getItem(_deviceKey(deviceId)) ??
            web.window.localStorage.getItem(_key) ??
            '',
      );
      return value?.clamp(-250, 250).toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  void saveOffsetMilliseconds(int value, {String? deviceId}) {
    try {
      web.window.localStorage.setItem(_deviceKey(deviceId), '$value');
    } catch (_) {
      // Private browsing or storage policy may disable localStorage.
    }
  }

  String _deviceKey(String? deviceId) =>
      deviceId == null ? _key : '$_key:$deviceId';
}
