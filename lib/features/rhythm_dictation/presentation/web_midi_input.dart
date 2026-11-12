import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// Browser Web MIDI input. Kept separate from the audio clock and UI so MIDI
/// timestamps are sampled synchronously at the received event boundary.
final class WebMidiInput {
  web.MIDIAccess? _access;
  final List<web.MIDIInput> _inputs = <web.MIDIInput>[];

  Future<String> connect(void Function() onHit) async {
    if (_access != null) return _deviceLabel;
    final web.MIDIAccess access = await web.window.navigator
        .requestMIDIAccess()
        .toDart;
    _access = access;
    final JSArray<JSString> keys = _objectKeys(access.inputs);
    var connected = 0;
    var label = 'MIDI input';
    for (final JSString key in keys.toDart) {
      final Object? raw = access.inputs.getProperty(key);
      if (raw == null) continue;
      final web.MIDIInput input = raw as web.MIDIInput;
      _inputs.add(input);
      await input.open().toDart;
      input.onmidimessage = ((web.Event event) {
        final web.MIDIMessageEvent message = event as web.MIDIMessageEvent;
        final List<int>? bytes = message.data?.toDart;
        if (bytes == null || bytes.length < 3) return;
        final int status = bytes[0] & 0xF0;
        if (status == 0x90 && bytes[2] > 0) onHit();
      }).toJS;
      connected++;
      label = input.name ?? label;
    }
    if (connected == 0) {
      await disconnect();
      throw StateError('No MIDI input device is available.');
    }
    return connected == 1 ? label : '$connected MIDI inputs';
  }

  String get _deviceLabel => _inputs.firstOrNull?.name ?? 'MIDI input';

  Future<void> disconnect() async {
    for (final web.MIDIInput input in _inputs) {
      input.onmidimessage = null;
      await input.close().toDart;
    }
    _inputs.clear();
    _access = null;
  }
}

@JS('Object.keys')
external JSArray<JSString> _objectKeys(JSAny object);
