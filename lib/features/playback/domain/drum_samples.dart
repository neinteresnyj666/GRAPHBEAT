import '../../editor/domain/entities/instrument.dart';

import 'dart:typed_data';

import '../../editor/domain/entities/note.dart';
import '../../editor/domain/entities/pattern.dart';

abstract final class DrumSamples {
  static const files = <String, String>{
    'closed-hi-hat': 'closed_hi-hat.wav',
    'closed-hi-hat-accent': 'closed_hi-hat_accent.wav',
    'open-hi-hat': 'open_hi-hat.wav',
    'pedal-hi-hat': 'pedal_hi-hat.wav',
    'hi-hat-splash': 'hi-hat_splash.wav',
    'snare': 'snare.wav',
    'snare-accent': 'snare_accent.wav',
    'snare-ghost': 'snare_ghost.wav',
    'kick': 'kick.wav',
    'kick-f': 'kick_f_temp.wav',
    'high-tom': 'high_tom.wav',
    'mid-tom': 'mid_tom.wav',
    'low-tom': 'low_tom.wav',
    'very-low-tom': 'very_low_tom.wav',
    'crash': 'crash_high.wav',
    'crash-2': 'crash_medium.wav',
    'crash-2-choked': 'crash_medium.wav',
    'ride': 'ride.wav',
    'ride-edge': 'ride_edge.wav',
    'ride-edge-choked': 'ride_edge.wav',
    'ride-bell': 'ride_bell.wav',
    'china': 'china.wav',
    'cowbell': 'cowbell.wav',
    'splash': 'splash.wav',
    'stack': 'stack.wav',
    // Temporary, replaceable takes for supported drum techniques.
    'snare-side-stick': 'cross_stick.wav',
    'snare-rimshot': 'snare_rimshot.wav',
    'snare-rimshot-ghost': 'snare_rimshot_ghost.wav',
    'hi-hat-half-open': 'hi-hat_half_open.wav',
    'crash-choked': 'crash_high.wav',
    'ride-choked': 'ride_choked_temp.wav',
    'ride-bell-choked': 'ride_choked_temp.wav',
    'china-choked': 'china_choked_temp.wav',
    'splash-choked': 'splash_choked_temp.wav',
    'stack-choked': 'stack_choked_temp.wav',
  };

  static String keyFor(DrumNote note) {
    if (note.roll?.kind == RollKind.buzz &&
        DrumKit.familyId(note.instrumentId) == 'snare') {
      return 'snare-ghost';
    }
    return _key(note.instrumentId, note.articulation, note.technique);
  }

  static String keyForGrace(GraceHit hit) =>
      _key(hit.instrumentId, hit.articulation, hit.technique);

  static const metronomeKeys = {'metronome', 'metronome-up'};

  static Set<String> keysForPattern(DrumPattern pattern) {
    final keys = {...metronomeKeys};
    for (final measure in pattern.measures) {
      for (final note in measure.notes) {
        keys.add(keyFor(note));
        for (final grace in note.graceGroup?.hits ?? const <GraceHit>[]) {
          keys.add(keyForGrace(grace));
        }
      }
    }
    return keys;
  }

  static String _key(
    String instrumentId,
    NoteArticulation articulation,
    DrumTechnique technique,
  ) {
    instrumentId = DrumKit.canonicalId(instrumentId);
    if (instrumentId == 'kick-f') return 'kick-f';
    if (technique == DrumTechnique.standard) {
      technique = DrumKit.defaultTechnique(instrumentId);
    }
    // Keep physical cymbal variants distinct before reducing their IDs to a
    // notation family. Chokes use the matching cymbal recording and the
    // playback renderer shortens its tail.
    if (instrumentId == 'hi-hat-splash') return 'hi-hat-splash';
    if (instrumentId == 'crash-2' || instrumentId == 'crash-2-choked') {
      return 'crash-2';
    }
    if (instrumentId == 'crash-choked') return 'crash';
    if (instrumentId == 'ride-edge-choked') return 'ride-edge';
    if (DrumKit.familyId(instrumentId) == 'snare' &&
        technique == DrumTechnique.rimshot &&
        articulation == NoteArticulation.ghost) {
      return 'snare-rimshot-ghost';
    }
    if (technique == DrumTechnique.pedal) {
      return articulation == NoteArticulation.footSplash
          ? 'hi-hat-splash'
          : 'pedal-hi-hat';
    }
    instrumentId = DrumKit.familyId(instrumentId);
    if (technique == DrumTechnique.bell && instrumentId == 'ride') {
      return 'ride-bell';
    }
    if (technique == DrumTechnique.edge && instrumentId == 'ride') {
      return 'ride-edge';
    }
    if (technique == DrumTechnique.open &&
        const <String>{
          'hi-hat',
          'closed-hi-hat',
          'open-hi-hat',
        }.contains(instrumentId)) {
      return 'open-hi-hat';
    }
    if (technique == DrumTechnique.pedal &&
        const <String>{
          'hi-hat',
          'closed-hi-hat',
          'open-hi-hat',
        }.contains(instrumentId)) {
      return 'pedal-hi-hat';
    }
    if (articulation == NoteArticulation.footSplash &&
        instrumentId == 'pedal-hi-hat') {
      return 'hi-hat-splash';
    }
    if (technique == DrumTechnique.sideStick && instrumentId == 'snare') {
      return 'snare-side-stick';
    }
    if (technique == DrumTechnique.rimshot && instrumentId == 'snare') {
      return 'snare-rimshot';
    }
    if (technique == DrumTechnique.choked &&
        files.containsKey('$instrumentId-choked')) {
      return '$instrumentId-choked';
    }
    if (technique == DrumTechnique.halfOpen) {
      return 'hi-hat-half-open';
    }
    var key = instrumentId == 'hi-hat' ? 'closed-hi-hat' : instrumentId;
    if ((key == 'closed-hi-hat' || key == 'pedal-hi-hat') &&
        articulation == NoteArticulation.open) {
      key = 'open-hi-hat';
    }
    if (articulation == NoteArticulation.accent &&
        files.containsKey('$key-accent')) {
      return '$key-accent';
    }
    if (key == 'snare' && articulation == NoteArticulation.ghost) {
      return 'snare-ghost';
    }
    return key;
  }

  /// RIFF chunks may contain BEXT/JUNK metadata before the audio data.
  /// Decode signed PCM, mix channels and resample only when rates differ.
  static Float32List decode(Uint8List bytes, int targetRate) {
    final data = ByteData.sublistView(bytes);
    String tag(int offset) =>
        String.fromCharCodes(bytes.sublist(offset, offset + 4));
    if (bytes.length < 12 || tag(0) != 'RIFF' || tag(8) != 'WAVE') {
      throw const FormatException('Expected RIFF WAVE sample');
    }
    var channels = 0, rate = 0, bits = 0, format = 0, block = 0;
    var start = -1, length = 0;
    for (var offset = 12; offset + 8 <= bytes.length;) {
      final size = data.getUint32(offset + 4, Endian.little);
      final body = offset + 8;
      if (body + size > bytes.length) {
        throw const FormatException('Truncated WAV chunk');
      }
      if (tag(offset) == 'fmt ' && size >= 16) {
        format = data.getUint16(body, Endian.little);
        channels = data.getUint16(body + 2, Endian.little);
        rate = data.getUint32(body + 4, Endian.little);
        block = data.getUint16(body + 12, Endian.little);
        bits = data.getUint16(body + 14, Endian.little);
      } else if (tag(offset) == 'data') {
        start = body;
        length = size;
      }
      offset = body + size + size % 2;
    }
    if (format != 1 ||
        ![16, 24, 32].contains(bits) ||
        channels < 1 ||
        rate < 1 ||
        targetRate < 1 ||
        block != channels * (bits ~/ 8) ||
        start < 0 ||
        length == 0 ||
        length % block != 0) {
      throw const FormatException('Unsupported PCM WAV sample');
    }
    final mono = Float32List(length ~/ block);
    for (var frame = 0; frame < mono.length; frame++) {
      var value = 0.0;
      for (var channel = 0; channel < channels; channel++) {
        final at = start + frame * block + channel * (bits ~/ 8);
        if (bits == 24) {
          var raw =
              data.getUint8(at) |
              data.getUint8(at + 1) << 8 |
              data.getUint8(at + 2) << 16;
          if (raw & 0x800000 != 0) raw -= 0x1000000;
          value += raw / 8388608;
        } else if (bits == 16) {
          value += data.getInt16(at, Endian.little) / 32768;
        } else {
          value += data.getInt32(at, Endian.little) / 2147483648;
        }
      }
      mono[frame] = value / channels;
    }
    if (rate == targetRate) return mono;
    final result = Float32List((mono.length * targetRate / rate).round());
    for (var i = 0; i < result.length; i++) {
      final position = i * rate / targetRate;
      final left = position.floor().clamp(0, mono.length - 1);
      final right = (left + 1).clamp(0, mono.length - 1);
      result[i] = mono[left] + (mono[right] - mono[left]) * (position - left);
    }
    return result;
  }
}
