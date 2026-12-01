import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/tempo_region.dart';
import '../../editor/domain/services/rhythmic_performance.dart';
import '../../editor/presentation/controllers/editor_state.dart';
import '../../editor/presentation/painters/staff_painter.dart';
import '../../playback/data/drum_sample_bank.dart';
import '../../playback/domain/drum_samples.dart';
import '../../playback/domain/pattern_audio.dart';
import 'video_export_bridge.dart';
import 'video_export_plan.dart';

/// A separate modal job: never starts, records or changes the live transport.
class VideoExportDialog extends StatefulWidget {
  const VideoExportDialog({super.key, required this.state});
  final EditorState state;
  @override
  State<VideoExportDialog> createState() => _VideoExportDialogState();
}

class _VideoExportDialogState extends State<VideoExportDialog> {
  late bool _selection = widget.state.loopRange != null;
  bool _dark = false, _busy = false, _cancelled = false;
  int _repeats = 1, _width = 1280;
  double _progress = 0;
  String? _error;
  String _phase = '';
  Color get _ink => _dark ? Colors.white : Colors.black;
  Color get _background => _dark ? Colors.black : Colors.white;

  StudioPalette _palette(BuildContext context) => context.studio.copyWith(
    textPrimary: _ink,
    textSecondary: _ink,
    textDisabled: _ink,
    activeNote: _ink,
    inactiveNote: _ink,
    accent: _ink,
    gridPrimary: _ink,
    gridSecondary: _ink,
  );

  DrumPattern _page(VideoExportPlan plan, int index, int offset) {
    final bar = plan.score.measures[index];
    final feel = RhythmicPerformance(plan.audio).feelAtMeasure(index);
    return plan.score.copyWith(
      tempo: plan.audio.tempoAtTick(offset),
      tempoRegions: [
        for (final t in plan.audio.tempoRegions)
          if (t.startTick > offset && t.startTick < offset + bar.lengthTicks)
            TempoRegion(
              startTick: t.startTick - offset,
              endTick: math.min(t.endTick - offset, bar.lengthTicks),
              bpm: t.bpm,
            ),
      ],
      measures: [
        bar.copyWith(
          notation: bar.notation.tripletFeel != null || feel.index != 0
              ? bar.notation.copyWith(tripletFeel: feel)
              : bar.notation,
        ),
      ],
    );
  }

  Future<void> _export() async {
    final palette = _palette(context);
    setState(() {
      _busy = true;
      _cancelled = false;
      _error = null;
      _progress = 0;
      _phase = 'Preparing score and audio…';
    });
    try {
      // Check the exact resolution/encoder before preparing expensive frames.
      await activateVideoExport(_width, _width * 9 ~/ 16);
      final plan = VideoExportPlan(
        widget.state,
        selection: _selection,
        repetitions: _repeats,
      );
      final width = _width, height = width * 9 ~/ 16;
      final pages = <Uint8List>[];
      final painters = <StaffPainter>[];
      final scales = <double>[], tops = <double>[];
      for (final entry in plan.measures) {
        if (_cancelled) return;
        final painter = StaffPainter(
          pattern: _page(plan, entry.index, entry.offset),
          tieContext: plan.score,
          palette: palette,
          voicing: widget.state.voicing,
          singleMeasureWidth: 840,
          measureNumberOffset: entry.index,
        );
        final scale = math.min(
          (width - 96) / painter.width,
          (height - 160) / painter.renderedHeight,
        );
        final top = (height - painter.renderedHeight * scale) / 2;
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawRect(
          Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
          Paint()..color = _background,
        );
        final title = TextPainter(
          text: TextSpan(
            text: plan.score.name,
            style: TextStyle(
              fontFamily: 'Inter',
              color: _ink,
              fontSize: width / 64,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: width - 96);
        title.paint(canvas, const Offset(48, 30));
        canvas.translate(48, top);
        canvas.scale(scale);
        painter.paint(canvas, Size(painter.width, painter.renderedHeight));
        final picture = recorder.endRecording();
        ui.Image? image;
        try {
          image = await picture.toImage(width, height);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          if (bytes == null) {
            throw StateError('Could not render the video score.');
          }
          pages.add(
            bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          );
        } finally {
          image?.dispose();
          picture.dispose();
        }
        painters.add(painter);
        scales.add(scale);
        tops.add(top);
        if (mounted) {
          setState(() => _progress = .15 * pages.length / plan.measures.length);
        }
        await Future<void>.delayed(Duration.zero);
      }
      if (_cancelled) return;
      final bank = Map<String, Float32List>.from(
        await DrumSampleBank.load(keys: DrumSamples.keysForPattern(plan.audio)),
      );
      for (final e in plan.audio.instrumentSamples.entries) {
        bank['project:${e.key}'] = DrumSamples.decode(
          e.value.wavBytes,
          PatternAudio.sampleRate,
        );
      }
      final audio = await PatternAudio.renderVideoLoop(
        plan.audio,
        startTick: plan.start,
        endTick: plan.end,
        repetitions: _repeats,
        bank: bank,
        members: plan.members,
        cancelled: () => _cancelled,
      );
      if (_cancelled) return;
      const fps = 60;
      final frames = <List<num>>[];
      final samples = (audio.wav.length - 44) ~/ 2;
      final count = (samples * fps / PatternAudio.sampleRate).ceil();
      for (var frame = 0; frame < count; frame++) {
        // Global frame time, including pickup and repeats. Rounding each loop
        // independently would duplicate positions at non-frame-aligned joins.
        final tick = plan.tickForVideoFrame(frame, audio.leadSeconds);
        var page = plan.measures.length - 1;
        for (var i = 0; i < plan.measures.length; i++) {
          final entry = plan.measures[i];
          if (tick <
              entry.offset + plan.score.measures[entry.index].lengthTicks) {
            page = i;
            break;
          }
        }
        frames.add([
          page,
          48 +
              painters[page].xForTimelineTick(
                    tick - plan.measures[page].offset,
                  ) *
                  scales[page],
        ]);
        if (frame % 120 == 0) {
          if (_cancelled) return;
          await Future<void>.delayed(Duration.zero);
        }
      }
      if (mounted) {
        setState(() {
          _progress = .25;
          _phase = 'Encoding exact 60 fps frames…';
        });
      }
      final result = await recordScoreVideo(
        config: jsonEncode({
          'width': width,
          'height': height,
          'fps': fps,
          'ink': _dark ? '#ffffff' : '#000000',
          'frames': frames,
          'leadSeconds': audio.leadSeconds,
          'cycleSeconds': audio.cycleSeconds,
          'cursorTop': tops.reduce(math.min),
          'cursorBottom': List.generate(
            tops.length,
            (i) => tops[i] + painters[i].renderedHeight * scales[i],
          ).reduce(math.max),
        }),
        audio: audio.wav,
        pages: pages,
        onProgress: (p) {
          if (mounted && !_cancelled) setState(() => _progress = .25 + .75 * p);
        },
      );
      if (mounted && !_cancelled) Navigator.pop(context, result);
    } catch (e) {
      if (mounted && !_cancelled) setState(() => _error = e.toString());
    } finally {
      cancelVideoExport();
      if (mounted) setState(() => _busy = false);
    }
  }

  void _cancel() {
    if (_busy) {
      _cancelled = true;
      cancelVideoExport();
    } else {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _cancelled = true;
    cancelVideoExport();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    VideoExportPlan? plan;
    String? invalid;
    try {
      plan = VideoExportPlan(
        widget.state,
        selection: _selection,
        repetitions: _repeats,
      );
    } catch (e) {
      invalid = e.toString();
    }
    final supported = videoExportSupported();
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: const Text('Export video'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (plan != null)
                  Container(
                    height: 154,
                    color: _background,
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final entry = plan!.measures.first;
                        final painter = StaffPainter(
                          pattern: _page(plan, entry.index, entry.offset),
                          palette: _palette(context),
                          voicing: widget.state.voicing,
                          singleMeasureWidth: 840,
                        );
                        return FittedBox(
                          child: SizedBox(
                            width: painter.width,
                            height: painter.renderedHeight,
                            child: CustomPaint(painter: painter),
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final dark in [false, true])
                      ChoiceChip(
                        label: Text(dark ? 'White on black' : 'Black on white'),
                        selected: _dark == dark,
                        onSelected: _busy
                            ? null
                            : (_) => setState(() => _dark = dark),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                DropdownButtonFormField<bool>(
                  isExpanded: true,
                  initialValue: _selection,
                  decoration: const InputDecoration(labelText: 'Export range'),
                  items: [
                    const DropdownMenuItem(
                      value: false,
                      child: Text('Entire project'),
                    ),
                    if (widget.state.loopRange != null)
                      const DropdownMenuItem(
                        value: true,
                        child: Text('Selected loop range'),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (v) => setState(() => _selection = v!),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Expanded(child: Text('Repetitions')),
                    IconButton(
                      tooltip: 'Fewer repetitions',
                      onPressed: _busy || _repeats == 1
                          ? null
                          : () => setState(() => _repeats--),
                      icon: const Icon(Icons.remove),
                    ),
                    Text('$_repeats', key: const ValueKey('video-repetitions')),
                    IconButton(
                      tooltip: 'More repetitions',
                      onPressed: _busy || _repeats == 32
                          ? null
                          : () => setState(() => _repeats++),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: _width,
                  decoration: const InputDecoration(labelText: 'Resolution'),
                  items: const [
                    DropdownMenuItem(value: 1280, child: Text('720p')),
                    DropdownMenuItem(value: 1920, child: Text('1080p')),
                    DropdownMenuItem(value: 2560, child: Text('1440p')),
                    DropdownMenuItem(value: 3840, child: Text('4K · 2160p')),
                  ],
                  onChanged: _busy ? null : (v) => setState(() => _width = v!),
                ),
                const SizedBox(height: 8),
                Text(
                  plan == null
                      ? invalid!
                      : '${plan.measures.length} measures · ${(plan.cycleSeconds * _repeats).toStringAsFixed(1)} s · 60 fps · audio included',
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Uses the current voicing and playback filter. Every frame is encoded at an exact 1/60 s timestamp. Encoding speed does not affect playback smoothness.',
                  style: TextStyle(fontSize: 12),
                ),
                if (!supported)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text(
                      'Exact 60 fps export needs WebCodecs video and audio encoders, unavailable in this browser. Try a current Chrome or Edge browser.',
                    ),
                  ),
                if (_busy) ...[
                  const SizedBox(height: 16),
                  LinearProgressIndicator(value: _progress),
                  const SizedBox(height: 8),
                  Text(_phase),
                ],
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: SelectableText(
                      _error!,
                      style: TextStyle(color: context.studio.error),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _cancel,
            child: Text(_busy ? 'Cancel export' : 'Cancel'),
          ),
          FilledButton(
            onPressed: _busy || !supported || plan == null ? null : _export,
            child: const Text('Export video'),
          ),
        ],
      ),
    );
  }
}
