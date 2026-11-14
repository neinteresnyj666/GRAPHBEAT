import 'dart:math' as math;
import 'dart:typed_data';

import 'drum_samples.dart';

import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/instrument.dart';
import '../../editor/domain/entities/note.dart';

/// Offline synthesis: every onset is placed at its absolute PCM sample index.
/// UI timers never schedule musical events. Supplied recordings replace the
/// corresponding instruments; unmapped instruments retain their synthesis.
abstract final class PatternAudio {
  static const sampleRate = 48000;

  /// Переводит абсолютный тик в PCM sample index с округлением; tempo измеряется четвертями/минуту.
  static int sampleForTick(int tick, int tempo) =>
      (tick * 60 * sampleRate / (tempo * 960)).round();

  static int sampleForPatternTick(DrumPattern pattern, int tick) =>
      (pattern.secondsAtTick(tick) * sampleRate).round();

  /// Converts exact PPQ positions to a PCM boundary only at the renderer edge.
  static int sampleForPatternPosition(DrumPattern pattern, num tick) =>
      (pattern.secondsAtTick(tick) * sampleRate).round();

  /// Создаёт mono PCM16 WAV 48000 Hz. Максимум 10 минут; click добавляется только при явном запросе.
  static Uint8List render(
    DrumPattern pattern, {
    bool click = false,
    Map<String, Float32List> bank = const {},
  }) {
    final int graceLeadInTicks = _leadingGraceTicks(pattern);
    final int leadingSamples = sampleForPatternTick(pattern, graceLeadInTicks);
    final int length =
        leadingSamples + sampleForPatternTick(pattern, pattern.totalTicks);
    if (length > sampleRate * 600) {
      throw StateError('Playback/export is limited to 10 minutes.');
    }
    final samples = Float64List(length);
    final closedHatTicks = <double>[];
    var scanOffset = 0;
    for (final measure in pattern.measures) {
      for (final note in measure.notes) {
        if (const <String>{
              'hi-hat',
              'closed-hi-hat',
              'pedal-hi-hat',
            }.contains(note.instrumentId) &&
            note.articulation != NoteArticulation.open &&
            note.articulation != NoteArticulation.footSplash &&
            note.technique != DrumTechnique.halfOpen) {
          closedHatTicks.add(
            scanOffset + note.musicalPosition.approximateTicks,
          );
        }
      }
      scanOffset += measure.lengthTicks;
    }
    closedHatTicks.sort();

    var offset = 0;
    for (final m in pattern.measures) {
      for (final n in m.notes) {
        final instrument = DrumKit.requireById(n.instrumentId);
        for (final GraceHit grace in n.graceGroup?.hits ?? const <GraceHit>[]) {
          final DrumNote graceNote = DrumNote(
            id: grace.id,
            instrumentId: grace.instrumentId,
            tick: 0,
            durationTicks: 40,
            velocity: grace.velocity,
            articulation: grace.articulation,
            technique: grace.technique,
          );
          final Float32List? graceSample = bank[DrumSamples.keyFor(graceNote)];
          if (graceSample == null) continue;
          final int graceStart = _shiftedPatternSample(
            pattern,
            offset +
                n.musicalPosition.approximateTicks -
                grace.delayTicksBefore,
            graceLeadInTicks,
          );
          final double graceGain = grace.velocity / 127 * .3;
          for (
            var sampleIndex = 0;
            sampleIndex < graceSample.length &&
                graceStart + sampleIndex < length;
            sampleIndex++
          ) {
            samples[graceStart + sampleIndex] +=
                graceSample[sampleIndex] * graceGain;
          }
        }
        final recording = bank[DrumSamples.keyFor(n)];
        final List<double> rollOffsets =
            n.roll?.strokeOffsets(n.musicalDuration) ?? const <double>[0];
        var duration = switch (instrument.family) {
          InstrumentFamily.bassDrum => .32,
          InstrumentFamily.snare => .18,
          InstrumentFamily.hiHat =>
            n.articulation == NoteArticulation.open ||
                    n.articulation == NoteArticulation.footSplash ||
                    n.technique == DrumTechnique.halfOpen ||
                    instrument.id == 'open-hi-hat'
                ? .6
                : .065,
          InstrumentFamily.tom => .3,
          InstrumentFamily.cymbal => .8,
          InstrumentFamily.percussion => .15,
        };
        if (recording != null) duration = recording.length / sampleRate;
        // A closed/pedal hat chokes the preceding open hat, including in the
        // following measure. Other instruments are unaffected.
        if (instrument.family == InstrumentFamily.hiHat &&
            (n.articulation == NoteArticulation.open ||
                n.articulation == NoteArticulation.footSplash ||
                n.technique == DrumTechnique.halfOpen ||
                instrument.id == 'open-hi-hat')) {
          final double? chokeTick = _firstTickAfter(
            closedHatTicks,
            offset + n.musicalPosition.approximateTicks,
          );
          if (chokeTick != null) {
            duration = math.min(
              duration,
              pattern.secondsAtTick(chokeTick) -
                  pattern.secondsAtTick(
                    offset + n.musicalPosition.approximateTicks,
                  ),
            );
          }
        }
        if (n.technique == DrumTechnique.choked) {
          duration = math.min(duration, .14);
        }
        final count = (duration * sampleRate).round();
        for (final double strokeOffset in rollOffsets) {
          final double strokeTick =
              offset + n.musicalPosition.approximateTicks + strokeOffset;
          final int start = _shiftedPatternSample(
            pattern,
            strokeTick,
            graceLeadInTicks,
          );
          if (recording != null) {
            for (
              var i = 0;
              i < count && i < recording.length && start + i < length;
              i++
            ) {
              final fade = count < recording.length
                  ? math.min(1.0, (count - i) / 100)
                  : 1.0;
              samples[start + i] +=
                  recording[i] * n.velocity / 127 * .38 * fade;
            }
            continue;
          }
          var noiseState = 12345 + instrument.midiNote + strokeOffset.round();
          double previousNoise = 0;
          for (var i = 0; i < count && start + i < length; i++) {
            final t = i / sampleRate;
            noiseState = (1664525 * noiseState + 1013904223) & 0x7fffffff;
            final noise = noiseState / 0x3fffffff - 1;
            final high = (noise - previousNoise) * .5;
            previousNoise = noise;
            final sound = switch (instrument.family) {
              InstrumentFamily.bassDrum =>
                math.sin(
                      2 * math.pi * (48 * t + 1.8 * (1 - math.exp(-t * 35))),
                    ) *
                    math.exp(-t * 15),
              InstrumentFamily.snare =>
                (.8 * high + .3 * math.sin(2 * math.pi * 180 * t)) *
                    math.exp(-t * 24),
              InstrumentFamily.hiHat =>
                high * math.exp(-t * (duration > .1 ? 9 : 65)) * .5,
              InstrumentFamily.tom =>
                math.sin(
                      2 * math.pi * (80 + (instrument.midiNote - 43) * 17) * t,
                    ) *
                    math.exp(-t * 13),
              InstrumentFamily.cymbal =>
                (high * .6 +
                        .15 *
                            math.sin(
                              2 * math.pi * (instrument.midiNote * 70) * t,
                            )) *
                    math.exp(-t * 6),
              InstrumentFamily.percussion =>
                (math.sin(2 * math.pi * 540 * t) +
                        .5 * math.sin(2 * math.pi * 800 * t)) *
                    math.exp(-t * 30) *
                    .4,
            };
            final fade = math.min(1.0, (count - i) / 100);
            samples[start + i] += sound * n.velocity / 127 * .38 * fade;
          }
        }
      }
      if (click) {
        for (
          var tick = 0;
          tick < m.lengthTicks;
          tick += m.timeSignature.pulseTicks
        ) {
          final start = _shiftedPatternSample(
            pattern,
            (offset + tick).toDouble(),
            graceLeadInTicks,
          );
          final clickSample = bank[tick == 0 ? 'metronome-up' : 'metronome'];
          if (clickSample != null) {
            for (var i = 0; i < clickSample.length && start + i < length; i++) {
              samples[start + i] += clickSample[i] * .5;
            }
          } else {
            for (var i = 0; i < 700 && start + i < length; i++) {
              samples[start + i] +=
                  .2 *
                  math.sin(
                    2 * math.pi * (tick == 0 ? 1600 : 1100) * i / sampleRate,
                  ) *
                  math.exp(-i / 100);
            }
          }
        }
      }
      offset += m.lengthTicks;
    }
    final bytes = ByteData(44 + length * 2);
    void ascii(int at, String value) {
      for (var i = 0; i < value.length; i++) {
        bytes.setUint8(at + i, value.codeUnitAt(i));
      }
    }

    ascii(0, 'RIFF');
    bytes.setUint32(4, 36 + length * 2, Endian.little);
    ascii(8, 'WAVE');
    ascii(12, 'fmt ');
    bytes.setUint32(16, 16, Endian.little);
    bytes.setUint16(20, 1, Endian.little);
    bytes.setUint16(22, 1, Endian.little);
    bytes.setUint32(24, sampleRate, Endian.little);
    bytes.setUint32(28, sampleRate * 2, Endian.little);
    bytes.setUint16(32, 2, Endian.little);
    bytes.setUint16(34, 16, Endian.little);
    ascii(36, 'data');
    bytes.setUint32(40, length * 2, Endian.little);
    for (var i = 0; i < length; i++) {
      bytes.setInt16(
        44 + i * 2,
        (samples[i].clamp(-1, 1) * 32767).round(),
        Endian.little,
      );
    }
    return bytes.buffer.asUint8List();
  }

  /// Moves the rendered transport forward only when a grace stroke would
  /// otherwise need audio before sample zero. The added leading silence keeps
  /// the pickup and the principal hit distinct in a finite WAV file.
  static int _leadingGraceTicks(DrumPattern pattern) {
    var offset = 0;
    var lead = 0;
    for (final measure in pattern.measures) {
      for (final note in measure.notes) {
        final int absoluteTick = offset + note.tick;
        for (final GraceHit grace
            in note.graceGroup?.hits ?? const <GraceHit>[]) {
          lead = math.max(lead, grace.delayTicksBefore - absoluteTick);
        }
      }
      offset += measure.lengthTicks;
    }
    return math.max(0, lead);
  }

  static int _shiftedPatternSample(
    DrumPattern pattern,
    double tick,
    int leadTicks,
  ) {
    final int leadingSamples = sampleForPatternTick(pattern, leadTicks);
    if (tick >= 0) {
      return leadingSamples + sampleForPatternPosition(pattern, tick);
    }
    final int samplesBeforeStart =
        (-tick * 60 * sampleRate / (pattern.tempo * 960)).round();
    return math.max(0, leadingSamples - samplesBeforeStart);
  }

  /// Returns the next closed/pedal hat onset after [tick] in logarithmic time.
  static double? _firstTickAfter(List<double> sortedTicks, double tick) {
    var low = 0;
    var high = sortedTicks.length;
    while (low < high) {
      final int middle = (low + high) ~/ 2;
      if (sortedTicks[middle] <= tick) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low < sortedTicks.length ? sortedTicks[low] : null;
  }
}
