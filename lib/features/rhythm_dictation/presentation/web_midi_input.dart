import 'dart:async';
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
  WebMidiInput({Future<web.MIDIAccess> Function()? requestAccess})
    : _request =
          requestAccess ??
          (() => web.window.navigator.requestMIDIAccess().toDart);
  final Future<web.MIDIAccess> Function() _request;
  web.MIDIAccess? _access;
  web.MIDIInput? _input;
  JSFunction? _messageListener;
  MidiInputMessageHandler? _onMessage;
  void Function(bool connected)? _onConnectionChanged;
  JSFunction? _stateListener;
  String? _wantedId;
  int _generation = 0;
  bool _syncing = false;
  bool _resync = false;

  Future<List<MidiInputDevice>> listInputs() async {
    final web.MIDIAccess access = await _requestAccess();
    return _inputsFrom(access);
  }

  Future<String> connect(
    MidiInputMessageHandler onMessage, {
    String? deviceId,
    void Function(bool connected)? onConnectionChanged,
  }) async {
    await disconnect();
    final generation = _generation;
    final access = await _requestAccess();
    if (generation != _generation) {
      throw StateError('MIDI connection cancelled.');
    }
    final devices = _inputsFrom(access);
    if (devices.isEmpty) throw StateError('No MIDI input device is available.');
    final selected = deviceId == null
        ? devices.first
        : devices.firstWhere(
            (d) => d.id == deviceId,
            orElse: () => throw StateError(
              'The selected MIDI input is no longer available.',
            ),
          );
    _wantedId = selected.id;
    _onMessage = onMessage;
    _onConnectionChanged = onConnectionChanged;
    final listener = ((web.Event event) {
      if (_wantedId == null) return;
      unawaited(
        _syncInput().catchError((Object error) {
          if (generation == _generation) _onConnectionChanged?.call(false);
        }),
      );
    }).toJS;
    _stateListener = listener;
    access.addEventListener('statechange', listener);
    try {
      await _syncInput();
      if (generation != _generation ||
          _input == null ||
          _input!.connection != 'open') {
        throw StateError('MIDI input could not be opened.');
      }
      return selected.name;
    } catch (_) {
      if (generation == _generation) await disconnect();
      rethrow;
    }
  }

  Future<void> _syncInput() async {
    if (_syncing) {
      _resync = true;
      return;
    }
    final generation = _generation;
    final id = _wantedId, access = _access;
    if (id == null || access == null) return;
    _syncing = true;
    try {
      web.MIDIInput? current;
      for (final port in _inputMapValues(access)) {
        if (port.id == id && port.state == 'connected') {
          current = port;
          break;
        }
      }
      if (current == null) {
        _detachMessageListener();
        _onConnectionChanged?.call(false);
        return;
      }
      if (_input != current) {
        _detachMessageListener();
        final input = current;
        final listener = ((web.Event event) {
          if (_generation != generation || _input != input) return;
          bool noteOn = false;
          try {
            final bytes = (event as web.MIDIMessageEvent).data?.toDart;
            noteOn =
                bytes != null &&
                bytes.length >= 3 &&
                (bytes[0] & 0xF0) == 0x90 &&
                bytes[2] > 0;
          } catch (_) {
            // Non-note traffic never becomes a scored attack.
          }
          _onMessage?.call(noteOn: noteOn, performanceTimeMs: event.timeStamp);
        }).toJS;
        _input = input;
        _messageListener = listener;
        input.addEventListener('midimessage', listener);
      }
      if (current.connection != 'open') await current.open().toDart;
      if (generation == _generation && _input == current) {
        _onConnectionChanged?.call(
          current.state == 'connected' && current.connection == 'open',
        );
      }
    } finally {
      _syncing = false;
      if (_resync) {
        _resync = false;
        unawaited(
          _syncInput().catchError((Object error) {
            if (generation == _generation) _onConnectionChanged?.call(false);
          }),
        );
      }
    }
  }

  void _detachMessageListener() {
    final input = _input, listener = _messageListener;
    if (input != null && listener != null) {
      input.removeEventListener('midimessage', listener);
    }
    _input = null;
    _messageListener = null;
  }

  Future<web.MIDIAccess> _requestAccess() async {
    final web.MIDIAccess? existing = _access;
    if (existing != null) return existing;
    final web.MIDIAccess access = await _request();
    _access = access;
    return access;
  }

  List<MidiInputDevice> _inputsFrom(web.MIDIAccess access) {
    final devices = _inputMapValues(access)
        .where((p) => p.state == 'connected')
        .map(
          (input) => MidiInputDevice(
            id: input.id,
            name: input.name?.trim().isNotEmpty == true
                ? input.name!.trim()
                : 'MIDI input',
          ),
        )
        .toList(growable: false);
    // Launchkey exposes a separate DAW/control endpoint. Preserve explicit
    // selection, but default to its musical Note On port, not map order.
    bool daw(MidiInputDevice d) => RegExp(
      r'(^|\W)(daw|midiin2)(\W|$)',
      caseSensitive: false,
    ).hasMatch(d.name);
    return [...devices.where((d) => !daw(d)), ...devices.where(daw)];
  }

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
    _generation++;
    _wantedId = null;
    final input = _input;
    final listener = _stateListener;
    _stateListener = null;
    if (listener != null) _access?.removeEventListener('statechange', listener);
    _detachMessageListener();
    _onMessage = null;
    _onConnectionChanged = null;
    if (input != null) {
      try {
        await input.close().toDart;
      } catch (_) {
        /* Already disconnected. */
      }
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
