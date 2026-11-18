@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;
import 'package:ostinato/features/rhythm_dictation/presentation/web_midi_input.dart';

import 'midi_input_fixture.dart';

void main() {
  test('Note On from any channel survives browser interop; zero velocity is not an attack', () async {
    final f = fixture();
    final input = WebMidiInput(
      requestAccess: () async => f.getProperty<web.MIDIAccess>('access'.toJS),
    );
    addTearDown(input.disconnect);
    final received = <bool>[];
    await input.connect(({required noteOn, required performanceTimeMs}) {
      received.add(noteOn);
      expect(performanceTimeMs, isNonNegative);
    }, deviceId: 'notes');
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
    expect(received, [true, true, false, false, false]);
  });
  test(
    'default input prefers the musical port over Launchkey DAW port',
    () async {
      final f = fixture();
      final input = WebMidiInput(
        requestAccess: () async => f.getProperty<web.MIDIAccess>('access'.toJS),
      );
      addTearDown(input.disconnect);
      final name = await input.connect(
        ({required noteOn, required performanceTimeMs}) {},
      );
      expect(name, 'Launchkey Mini MK3');
    },
  );
  test('replacement port with same ID resumes Note On delivery', () async {
    final f = fixture();
    final input = WebMidiInput(
      requestAccess: () async => f.getProperty<web.MIDIAccess>('access'.toJS),
    );
    addTearDown(input.disconnect);
    var count = 0;
    await input.connect(({required noteOn, required performanceTimeMs}) {
      if (noteOn) count++;
    }, deviceId: 'notes');
    f.callMethod('replace'.toJS);
    await Future<void>.delayed(Duration.zero);
    f.callMethod(
      'emit'.toJS,
      'notes'.toJS,
      [0x90, 60, 100].map((n) => n.toJS).toList().toJS,
    );
    expect(count, 1);
  });
  test('connect reopens a cached closed port', () async {
    final f = fixture();
    final input = WebMidiInput(
      requestAccess: () async => f.getProperty<web.MIDIAccess>('access'.toJS),
    );
    addTearDown(input.disconnect);
    await input.connect(
      ({required noteOn, required performanceTimeMs}) {},
      deviceId: 'notes',
    );
    f.callMethod('close'.toJS);
    await input.connect(
      ({required noteOn, required performanceTimeMs}) {},
      deviceId: 'notes',
    );
    expect(f.callMethod<JSNumber>('opens'.toJS).toDartInt, greaterThan(1));
  });
}
