import 'package:web/web.dart' as web;

String? readMetronomePresets() =>
    web.window.localStorage.getItem('graphbeat.metronome.v1');
void writeMetronomePresets(String value) =>
    web.window.localStorage.setItem('graphbeat.metronome.v1', value);
