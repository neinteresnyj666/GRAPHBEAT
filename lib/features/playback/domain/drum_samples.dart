import 'dart:typed_data';

import '../../editor/domain/entities/note.dart';

abstract final class DrumSamples {
  static const files = <String, String>{
    'closed-hi-hat': 'closed_hi-hat.wav',
    'closed-hi-hat-accent': 'closed_hi-hat_accent.wav',
    'open-hi-hat': 'open_hi-hat.wav',
    'pedal-hi-hat': 'pedal_hi-hat.wav',
    'snare': 'snare.wav',
    'snare-accent': 'snare_accent.wav',
    'snare-ghost': 'snare_ghost.wav',
    'kick': 'kick.wav',
    'high-tom': 'high_tom.wav',
    'mid-tom': 'mid_tom.wav',
    'low-tom': 'low_tom.wav',
    'crash': 'crash.wav',
    'ride': 'ride.wav',
    'ride-bell': 'ride_bell.wav',
    'china': 'china.wav',
    'cowbell': 'cowbell.wav',
    'splash': 'splash.wav',
    'stack': 'stack.wav',
    // Temporary, replaceable takes for the new drum techniques.
    'snare-side-stick': 'snare_side_stick_temp.wav',
    'snare-rimshot': 'snare_rimshot_temp.wav',
    'snare-dead-stroke': 'snare_dead_stroke_temp.wav',
    'tom-dead-stroke': 'tom_dead_stroke_temp.wav',
    'hi-hat-half-open': 'hi-hat_half_open_temp.wav',
    'crash-choked': 'cymbal_choked_temp.wav',
    'ride-choked': 'ride_choked_temp.wav',
    'ride-bell-choked': 'ride_choked_temp.wav',
    'china-choked': 'china_choked_temp.wav',
    'splash-choked': 'splash_choked_temp.wav',
    'stack-choked': 'stack_choked_temp.wav',
    'snare-buzz-roll': 'snare_buzz_roll_temp.wav',
    'tom-buzz-roll': 'tom_buzz_roll_temp.wav',
  };

  static String keyFor(DrumNote note) {
    if (note.roll?.kind == RollKind.buzz) {
      return note.instrumentId == 'snare'
          ? 'snare-buzz-roll'
          : note.instrumentId.endsWith('tom')
          ? 'tom-buzz-roll'
          : note.instrumentId;
    }
    if (note.technique == DrumTechnique.sideStick &&
        note.instrumentId == 'snare') {
      return 'snare-side-stick';
    }
    if (note.technique == DrumTechnique.rimshot &&
        note.instrumentId == 'snare') {
      return 'snare-rimshot';
    }
    if (note.technique == DrumTechnique.deadStroke) {
      return note.instrumentId == 'snare'
          ? 'snare-dead-stroke'
          : note.instrumentId.endsWith('tom')
          ? 'tom-dead-stroke'
          : note.instrumentId;
    }
    if (note.technique == DrumTechnique.choked &&
        files.containsKey('${note.instrumentId}-choked')) {
      return '${note.instrumentId}-choked';
    }
    if (note.technique == DrumTechnique.halfOpen) {
      return 'hi-hat-half-open';
    }
    var key = note.instrumentId == 'hi-hat'
        ? 'closed-hi-hat'
        : note.instrumentId;
    if ((key == 'closed-hi-hat' || key == 'pedal-hi-hat') &&
        (note.articulation == NoteArticulation.open ||
            note.technique == DrumTechnique.halfOpen)) {
      key = 'open-hi-hat';
    }
    if (note.articulation == NoteArticulation.accent &&
        files.containsKey('$key-accent')) {
      return '$key-accent';
    }
    if (key == 'snare' && note.articulation == NoteArticulation.ghost) {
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
