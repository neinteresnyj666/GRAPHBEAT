import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

typedef MidiInputMessageHandler = void Function({
  required bool noteOn,
  required double performanceTimeMs,
});

/// Browser Web MIDI input. Kept separate from the audio clock and UI so MIDI
/// timestamps are sampled synchronously at the received event boundary.
final class WebMidiInput {
  web.MIDIAccess? _access;
  web.MIDIInput? _input;
  JSFunction? _messageListener;
  MidiInputMessageHandler? _onMessage;

  Future<List<MidiInputDevice>> listInputs() async {
    final web.MIDIAccess access = await _requestAccess();
    return _inputsFrom(access);
  }

  Future<String> connect(
    MidiInputMessageHandler onMessage, {
    String? deviceId,
  }) async {
    if (_input != null && (deviceId == null || _input!.id == deviceId)) {
      _onMessage = onMessage;
      return _input!.name ?? 'MIDI input';
    }
    await disconnect();
    final web.MIDIAccess access = await _requestAccess();
    try {
      final List<MidiInputDevice> devices = _inputsFrom(access);
      if (devices.isEmpty) {
        throw StateError('No MIDI input device is available.');
      }
      final MidiInputDevice selected = deviceId == null
          ? devices.first
          : devices.firstWhere(
              (MidiInputDevice device) => device.id == deviceId,
              orElse: () => throw StateError(
                'The selected MIDI input is no longer available.',
              ),
            );
      final web.MIDIInput input = _inputMapValues(access)
          .firstWhere((web.MIDIInput input) => input.id == selected.id);
      _onMessage = onMessage;
      final JSFunction listener = ((web.Event event) {
        // Always report that the selected port sent something. Parsing the
        // event is deliberately isolated so an unexpected browser interop
        // shape cannot suppress the MIDI activity indicator.
        bool noteOn = false;
        try {
          final web.MIDIMessageEvent message = event as web.MIDIMessageEvent;
          final List<int>? bytes = message.data?.toDart;
          noteOn =
              bytes != null &&
              bytes.length >= 3 &&
              (bytes[0] & 0xF0) == 0x90 &&
              bytes[2] > 0;
        } catch (_) {
          // The activity callback below still gives visible feedback if this
          // browser exposes MIDIMessageEvent.data in an unexpected form.
        }
        _onMessage?.call(noteOn: noteOn, performanceTimeMs: event.timeStamp);
      }).toJS;
      _messageListener = listener;
      _input = input;
      input.addEventListener('midimessage', listener);
      await input.open().toDart;
      return input.name ?? 'MIDI input';
    } catch (_) {
      await disconnect();
      rethrow;
    }
  }

  Future<web.MIDIAccess> _requestAccess() async {
    final web.MIDIAccess? existing = _access;
    if (existing != null) return existing;
    final web.MIDIAccess access = await web.window.navigator
        .requestMIDIAccess()
        .toDart;
    _access = access;
    return access;
  }

  List<MidiInputDevice> _inputsFrom(web.MIDIAccess access) =>
      _inputMapValues(access)
          .map(
            (web.MIDIInput input) => MidiInputDevice(
              id: input.id,
              name: input.name?.trim().isNotEmpty == true
                  ? input.name!.trim()
                  : 'MIDI input',
            ),
          )
          .toList(growable: false);

  Iterable<web.MIDIInput> _inputMapValues(web.MIDIAccess access) {
    // MIDIInputMap is map-like, not a plain object: Object.keys() returns an
    // empty list even when the browser has MIDI ports. Enumerate its values.
    final JSFunction values = access.inputs.getProperty<JSFunction>(
      'values'.toJS,
    );
    final JSAny? iterator = values.callAsFunction(access.inputs);
    if (iterator == null) {
      throw StateError('The browser returned an invalid MIDI input map.');
    }
    final JSArray<JSAny?> inputs = _arrayFrom(iterator);
    return inputs.toDart.whereType<JSAny>().map(
      (JSAny raw) => raw as web.MIDIInput,
    );
  }

  Future<void> disconnect() async {
    final web.MIDIInput? input = _input;
    _input = null;
    _onMessage = null;
    if (input != null) {
      final JSFunction? listener = _messageListener;
      _messageListener = null;
      if (listener != null) {
        input.removeEventListener('midimessage', listener);
      }
      await input.close().toDart;
    }
  }
}

final class MidiInputDevice {
  const MidiInputDevice({required this.id, required this.name});

  final String id;
  final String name;
}

@JS('Array.from')
external JSArray<JSAny?> _arrayFrom(JSAny iterable);
