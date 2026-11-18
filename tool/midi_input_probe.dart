import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import '../test/web/midi_input_fixture.dart';

import 'package:ostinato/features/rhythm_dictation/presentation/web_midi_input.dart';

Future<void> main() async {
  final output = web.document.createElement('pre')..id = 'probe-results';
  web.document.body!.append(output);
  var failed = 0;
  void log(String text) =>
      output.textContent = (output.textContent ?? '') + text;
  Future<void> run(String name, Future<bool> Function() action) async {
    try {
      if (!await action()) throw StateError('expectation failed');
      log('PASS $name\n');
    } catch (e) {
      failed++;
      log('FAIL $name: $e\n');
    }
  }

  await run('Note On / Note Off parsing on selected musical port', () async {
    final f = fixture();
    final midi = WebMidiInput(
      requestAccess: () async => f.getProperty<web.MIDIAccess>('access'.toJS),
    );
    final values = <bool>[];
    await midi.connect(
      ({required noteOn, required performanceTimeMs}) => values.add(noteOn),
      deviceId: 'notes',
    );
    for (final bytes in [
      [0x90, 60, 100],
      [0x99, 36, 90],
      [0x90, 60, 0],
      [0x80, 60, 64],
      [0xf8],
    ]) {
      f.callMethod(
        'emit'.toJS,
        'notes'.toJS,
        bytes.map((n) => n.toJS).toList().toJS,
      );
    }
    await midi.disconnect();
    return values.join(',') == 'true,true,false,false,false';
  });
  await run('Default input chooses Launchkey notes, not DAW', () async {
    final f = fixture();
    final midi = WebMidiInput(
      requestAccess: () async => f.getProperty<web.MIDIAccess>('access'.toJS),
    );
    final name = await midi.connect(
      ({required noteOn, required performanceTimeMs}) {},
    );
    await midi.disconnect();
    return name == 'Launchkey Mini MK3';
  });
  await run('Reconnect same ID with replacement MIDIInput', () async {
    final f = fixture();
    final midi = WebMidiInput(
      requestAccess: () async => f.getProperty<web.MIDIAccess>('access'.toJS),
    );
    var hits = 0;
    await midi.connect(({required noteOn, required performanceTimeMs}) {
      if (noteOn) hits++;
    }, deviceId: 'notes');
    f.callMethod('replace'.toJS);
    await Future<void>.delayed(Duration.zero);
    f.callMethod(
      'emit'.toJS,
      'notes'.toJS,
      [0x90, 60, 100].map((n) => n.toJS).toList().toJS,
    );
    await midi.disconnect();
    return hits == 1;
  });
  await run('Closed cached port is reopened', () async {
    final f = fixture();
    final midi = WebMidiInput(
      requestAccess: () async => f.getProperty<web.MIDIAccess>('access'.toJS),
    );
    await midi.connect(
      ({required noteOn, required performanceTimeMs}) {},
      deviceId: 'notes',
    );
    f.callMethod('close'.toJS);
    await midi.connect(
      ({required noteOn, required performanceTimeMs}) {},
      deviceId: 'notes',
    );
    final opens = f.callMethod<JSNumber>('opens'.toJS).toDartInt;
    await midi.disconnect();
    return opens > 1;
  });
  log('\n$failed failures');
}
