import '../../editor/domain/services/rhythmic_performance.dart';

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

  /// Grace attacks can precede tick zero. There is no earlier tempo/feel
  /// context before the project starts, so extrapolate the opening tempo.
  static double secondsForPreRollTicks(DrumPattern pattern, num ticks) =>
      ticks * 60 / (pattern.tempoAtTick(0) * 960);

  /// Создаёт mono PCM16 WAV 48000 Hz. Максимум 10 минут; click добавляется только при явном запросе.
  static Uint8List render(
    DrumPattern pattern, {
    bool click = false,
    Map<String, Float32List> bank = const {},
  }) {
    final job = _prepareRender(pattern, click: click, bank: bank);
    for (var block = 0; block < job.blockCount; block++) {
      job.renderBlock(block);
    }
    return job.result;
  }

  /// Lets the browser paint between PCM blocks during an interactive export.
  static Future<Uint8List> renderCooperatively(
    DrumPattern pattern, {
    bool click = false,
    Map<String, Float32List> bank = const {},
  }) async {
    final job = _prepareRender(pattern, click: click, bank: bank);
    for (var block = 0; block < job.blockCount; block++) {
      job.renderBlock(block);
      if (block + 1 < job.blockCount) {
        await Future<void>.delayed(Duration.zero);
      }
    }
    return job.result;
  }

  static _PcmRender _prepareRender(
    DrumPattern pattern, {
    required bool click,
    required Map<String, Float32List> bank,
  }) {
    final int graceLeadInTicks = _leadingGraceTicks(pattern);
    final int leadingSamples = sampleForPatternTick(pattern, graceLeadInTicks);
    final int length =
        leadingSamples + sampleForPatternTick(pattern, pattern.totalTicks);
    if (length > sampleRate * 600) {
      throw StateError('Playback/export is limited to 10 minutes.');
    }
    final job = _PcmRender(length);
    final closedHatTicks = <double>[];
    var scanOffset = 0;
    for (final measure in pattern.measures) {
      for (final note in measure.notes) {
        if (RhythmicPerformance(pattern).isContinuation(measure.id, note.id)) {
          continue;
        }
        if (const <String>{
              'hi-hat',
              'closed-hi-hat',
              'pedal-hi-hat',
            }.contains(note.instrumentId) &&
            note.articulation != NoteArticulation.open &&
            note.articulation != NoteArticulation.footSplash &&
            note.technique != DrumTechnique.halfOpen &&
            note.technique != DrumTechnique.open) {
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
        if (RhythmicPerformance(pattern).isContinuation(m.id, n.id)) continue;
        final instrument = DrumKit.requireById(n.instrumentId);
        for (final GraceHit grace in n.graceGroup?.hits ?? const <GraceHit>[]) {
          final Float32List? graceSample = bank[DrumSamples.keyForGrace(grace)];
          if (graceSample == null) continue;
          final int graceStart = _shiftedPatternSample(
            pattern,
            offset +
                n.musicalPosition.approximateTicks +
                n.graceGroup!.offsetForHit(grace),
            graceLeadInTicks,
          );
          final double graceGain = n.graceGroup!.playbackGainFor(n.velocity);
          job.add(
            graceStart,
            graceSample.length,
            (index) => graceSample[index] * graceGain,
          );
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
                    n.technique == DrumTechnique.open ||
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
                n.technique == DrumTechnique.open ||
                instrument.id == 'open-hi-hat')) {
          final double? chokeTick = _firstTickAfter(
            closedHatTicks,
            offset + n.musicalPosition.approximateTicks,
          );
          if (chokeTick != null) {
            duration = math.min(
              duration,
              RhythmicPerformance(pattern).secondsAt(pattern, chokeTick) -
                  RhythmicPerformance(pattern).secondsAt(
                    pattern,
                    offset + n.musicalPosition.approximateTicks,
                  ),
            );
          }
        }
        if (n.technique == DrumTechnique.choked) {
          duration = math.min(duration, .14);
        }
        final count = (duration * sampleRate).round();
        for (final (strokeIndex, strokeOffset) in rollOffsets.indexed) {
          final velocity =
              n.roll?.velocityForStroke(strokeIndex, n.velocity) ?? n.velocity;
          final double strokeTick =
              offset + n.musicalPosition.approximateTicks + strokeOffset;
          final int start = _shiftedPatternSample(
            pattern,
            strokeTick,
            graceLeadInTicks,
          );
          if (recording != null) {
            job.add(start, math.min(count, recording.length), (i) {
              final fade = count < recording.length
                  ? math.min(1.0, (count - i) / 100)
                  : 1.0;
              return recording[i] * velocity / 127 * .38 * fade;
            });
            continue;
          }
          var noiseState =
              12345 +
              instrument.midiNote +
              (n.roll?.sourcePair != null ? 0 : strokeOffset.round());
          double previousNoise = 0;
          job.add(start, count, (i) {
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
            return sound * velocity / 127 * .38 * fade;
          });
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
            job.add(start, clickSample.length, (i) => clickSample[i] * .5);
          } else {
            job.add(start, 700, (i) {
              return .2 *
                  math.sin(
                    2 * math.pi * (tick == 0 ? 1600 : 1100) * i / sampleRate,
                  ) *
                  math.exp(-i / 100);
            });
          }
        }
      }
      offset += m.lengthTicks;
    }
    return job;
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
          lead = math.max(
            lead,
            -note.graceGroup!.offsetForHit(grace) - absoluteTick,
          );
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
      return leadingSamples +
          (RhythmicPerformance(pattern).secondsAt(pattern, tick) * sampleRate)
              .round();
    }
    final int samplesBeforeStart =
        (secondsForPreRollTicks(pattern, -tick) * sampleRate).round();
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

/// Mixes contributors in score order into one reusable block. Keeping the
/// order also preserves rounding at the PCM16 boundary.
final class _PcmRender {
  _PcmRender(this.length)
    : _output = ByteData(44 + length * 2),
      _blocks = List.generate(
        (length + _blockSize - 1) ~/ _blockSize,
        (_) => [],
      ) {
    _tag(0, 'RIFF');
    _output.setUint32(4, 36 + length * 2, Endian.little);
    _tag(8, 'WAVE');
    _tag(12, 'fmt ');
    _output.setUint32(16, 16, Endian.little);
    _output.setUint16(20, 1, Endian.little);
    _output.setUint16(22, 1, Endian.little);
    _output.setUint32(24, PatternAudio.sampleRate, Endian.little);
    _output.setUint32(28, PatternAudio.sampleRate * 2, Endian.little);
    _output.setUint16(32, 2, Endian.little);
    _output.setUint16(34, 16, Endian.little);
    _tag(36, 'data');
    _output.setUint32(40, length * 2, Endian.little);
  }

  static const int _blockSize = 16384;
  final int length;
  final ByteData _output;
  final List<List<({int start, int end, double Function(int) sample})>> _blocks;
  final Float64List _scratch = Float64List(_blockSize);

  int get blockCount => _blocks.length;
  Uint8List get result => _output.buffer.asUint8List();

  void _tag(int at, String tag) {
    for (var index = 0; index < tag.length; index++) {
      _output.setUint8(at + index, tag.codeUnitAt(index));
    }
  }

  void add(int start, int count, double Function(int) sample) {
    final end = math.min(length, start + count);
    if (end <= start) return;
    final voice = (start: start, end: end, sample: sample);
    for (
      var block = start ~/ _blockSize;
      block <= (end - 1) ~/ _blockSize;
      block++
    ) {
      _blocks[block].add(voice);
    }
  }

  void renderBlock(int index) {
    final start = index * _blockSize;
    final end = math.min(length, start + _blockSize);
    final count = end - start;
    _scratch.fillRange(0, count, 0);
    for (final voice in _blocks[index]) {
      final from = math.max(start, voice.start);
      final until = math.min(end, voice.end);
      for (var frame = from; frame < until; frame++) {
        _scratch[frame - start] += voice.sample(frame - voice.start);
      }
    }
    _blocks[index].clear();
    for (var frame = 0; frame < count; frame++) {
      _output.setInt16(
        44 + (start + frame) * 2,
        (_scratch[frame].clamp(-1, 1) * 32767).round(),
        Endian.little,
      );
    }
  }
}
