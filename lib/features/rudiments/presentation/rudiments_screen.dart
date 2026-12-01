import '../../learning/presentation/learning_center.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/widgets/studio_backdrop.dart';
import '../../../core/utilities/id_factory.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/staff_voicing.dart';
import '../../editor/presentation/painters/staff_painter.dart';
import '../../editor/presentation/widgets/tempo_control.dart';
import '../../playback/data/playback_preparation.dart';
import '../../playback/data/web_audio_engine.dart';
import '../domain/rudiment_catalog.dart';

/// Isolated reference workspace: no editor provider or project is mutated.
class RudimentsScreen extends StatefulWidget {
  const RudimentsScreen({
    super.key,
    this.active = true,
    this.onHome,
    this.onOpenCopy,
  });
  final bool active;
  final VoidCallback? onHome;
  final ValueChanged<DrumPattern>? onOpenCopy;
  @override
  State<RudimentsScreen> createState() => _RudimentsScreenState();
}

class _RudimentsScreenState extends State<RudimentsScreen> {
  final _inputFocus = FocusNode();
  @override
  void didUpdateWidget(RudimentsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) _stop();
    if (!oldWidget.active && widget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.active) _inputFocus.requestFocus();
      });
    }
  }

  Rudiment? _selected;
  int _tempo = 80, _generation = 0;
  bool _left = false,
      _expanded = false,
      _loop = true,
      _metronome = false,
      _playing = false,
      _busy = false;
  String? _error;
  DrumPattern? _pattern;
  final _tick = ValueNotifier<double?>(null);
  late final WebAudioEngine _engine;
  late final PlaybackPreparation _preparation;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.active) _inputFocus.requestFocus();
    });
    _engine = WebAudioEngine(
      onTick: (t) {
        if (mounted) _tick.value = t;
      },
      onComplete: () {
        if (mounted) {
          setState(() => _playing = false);
          _tick.value = null;
        }
      },
    );
    _preparation = PlaybackPreparation(_engine);
  }

  void _stop() {
    _generation++;
    _engine.stop();
    _tick.value = null;
    _playing = false;
    _busy = false;
  }

  void _choose(Rudiment? item) {
    _stop();
    setState(() {
      _selected = item;
      _error = null;
      _pattern = item?.pattern(
        tempo: _tempo,
        leftLead: _left,
        expanded: _expanded,
      );
    });
    if (_pattern != null) unawaited(_preparation.warmUp(_pattern!));
  }

  void _refresh() => _choose(_selected);
  void _tempoChanged(int value) {
    if (_busy) _stop();
    setState(() {
      _tempo = value;
      _pattern = _pattern?.copyWith(tempo: value);
    });
    if (_playing) {
      _engine.setTempoMap(_pattern!);
    } else if (_pattern != null) {
      unawaited(_preparation.warmUp(_pattern!));
    }
  }

  Future<void> _play() async {
    if (_playing) {
      setState(_stop);
      return;
    }
    if (_busy || _pattern == null) return;
    final token = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _engine.activateFromUserGesture();
      await _preparation.prepare(_pattern!);
      if (!mounted || token != _generation) return;
      await _engine.play(
        startTick: 0,
        endTick: _pattern!.totalTicks,
        loopStartTick: 0,
        loopEndTick: _pattern!.totalTicks,
        loop: _loop,
        metronome: _metronome,
        clickOnly: false,
      );
      if (!mounted || token != _generation) return;
      setState(() {
        _playing = true;
        _busy = false;
      });
    } catch (_) {
      if (mounted && token == _generation) {
        setState(() {
          _busy = false;
          _error = 'Audio could not start. Please try Play again.';
        });
      }
    }
  }

  @override
  void dispose() {
    _inputFocus.dispose();
    _generation++;
    _preparation.cancel();
    _engine.dispose();
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<StudioPalette>()!;
    return Scaffold(
      backgroundColor: p.background,
      body: SafeArea(
        child: StudioBackdrop(
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.space): () {
                if (_selected != null) _play();
              },
            },
            child: Focus(
              focusNode: _inputFocus,
              autofocus: true,
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Learning Center',
                          onPressed: () =>
                              showLearningCenter(context, topic: 'rudiments'),
                          icon: const Icon(
                            Icons.help_outline_rounded,
                            size: 19,
                          ),
                        ),
                        IconButton(
                          tooltip: _selected == null ? 'Home' : 'All rudiments',
                          onPressed: () {
                            if (_selected != null) {
                              _choose(null);
                            } else {
                              if (widget.onHome != null) {
                                widget.onHome!();
                              } else {
                                Navigator.of(context).pop();
                              }
                            }
                          },
                          icon: Icon(
                            _selected == null
                                ? Icons.home_outlined
                                : Icons.arrow_back_rounded,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _selected == null
                                ? '40 DRUM RUDIMENTS'
                                : _selected!.name,
                            style: TextStyle(
                              fontSize: _selected == null ? 28 : 24,
                              fontWeight: FontWeight.w600,
                              letterSpacing: _selected == null ? 3 : .3,
                            ),
                          ),
                        ),
                        if (_selected != null) ...[
                          IconButton(
                            tooltip: 'Previous rudiment',
                            onPressed: _selected!.number > 1
                                ? () =>
                                      _choose(rudiments[_selected!.number - 2])
                                : null,
                            icon: const Icon(Icons.chevron_left),
                          ),
                          Text(
                            '${_selected!.number.toString().padLeft(2, '0')} / 40',
                          ),
                          IconButton(
                            tooltip: 'Next rudiment',
                            onPressed: _selected!.number < 40
                                ? () => _choose(rudiments[_selected!.number])
                                : null,
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(60, 3, 0, 18),
                      child: Text(
                        _selected == null
                            ? 'REFERENCE / PERCUSSION · DRUM NOTATION · 4 FAMILIES'
                            : '${_selected!.family.label.toUpperCase()} · SNARE DRUM · ${_pattern!.measures.single.timeSignature}',
                        style: TextStyle(
                          fontSize: 11,
                          letterSpacing: 1.6,
                          color: p.textSecondary,
                        ),
                      ),
                    ),
                    Divider(color: p.border),
                    const SizedBox(height: 12),
                    Expanded(
                      child: _selected == null ? _catalog(p) : _detail(p),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _catalog(StudioPalette p) => LayoutBuilder(
    builder: (context, box) {
      final families = RudimentFamily.values;
      if (box.maxWidth >= 1000) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var index = 0; index < families.length; index++) ...[
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: SingleChildScrollView(
                          child: _familyContents(p, families[index]),
                        ),
                      ),
                    ),
                    if (index < families.length - 1)
                      SizedBox(width: 1, child: ColoredBox(color: p.border)),
                  ],
                ],
              ),
            ),
          ],
        );
      }

      final columns = box.maxWidth >= 620 ? 2 : 1;
      final cardWidth = (box.maxWidth - (columns - 1) * 20) / columns;
      return Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 20,
                    runSpacing: 24,
                    children: [
                      for (final family in families)
                        SizedBox(
                          width: cardWidth,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 10),
                            child: _familyContents(p, family),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _familyContents(StudioPalette p, RudimentFamily family) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 14, 12, 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              switch (family) {
                RudimentFamily.rolls => Icons.graphic_eq,
                RudimentFamily.paradiddles => Icons.swap_horiz,
                RudimentFamily.flams => Icons.music_note_outlined,
                RudimentFamily.drags => Icons.queue_music,
              },
              size: 25,
              color: p.textPrimary,
            ),
            const SizedBox(width: 12),
            Text(
              family.label.toUpperCase(),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Divider(color: p.border),
        const SizedBox(height: 8),
        for (final item in rudiments.where((r) => r.family == family))
          Semantics(
            button: true,
            label: '${item.number}. ${item.name}',
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                hoverColor: p.hoverOverlay,
                onTap: () => _choose(item),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 30,
                        child: Text(
                          item.number.toString().padLeft(2, '0'),
                          style: TextStyle(
                            fontSize: 13,
                            color: p.textSecondary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          item.name,
                          style: const TextStyle(fontSize: 14, height: 1.25),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
  Widget _detail(StudioPalette p) => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 14,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: _busy ? null : _play,
              icon: Icon(
                _playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
              ),
              label: Text(
                _busy
                    ? 'Preparing…'
                    : _playing
                    ? 'Stop'
                    : 'Play',
              ),
            ),
            SizedBox(
              width: 160,
              child: TempoControl(
                tempo: _tempo,
                onChanged: _tempoChanged,
                palette: p,
              ),
            ),
            FilterChip(
              label: const Text('Loop'),
              selected: _loop,
              onSelected: (v) {
                setState(() => _loop = v);
                _engine.setLoop(
                  v,
                  loopStartTick: 0,
                  loopEndTick: _pattern!.totalTicks,
                );
              },
            ),
            FilterChip(
              label: const Text('Metronome'),
              selected: _metronome,
              onSelected: (v) {
                setState(() => _metronome = v);
                _engine.setMetronome(v);
              },
            ),
            FilterChip(
              label: const Text('Left lead'),
              selected: _left,
              onSelected: (v) {
                _left = v;
                _refresh();
              },
            ),
            FilterChip(
              label: const Text('Expanded rolls'),
              selected: _expanded && _selected!.number != 4,
              onSelected: _selected!.number == 4
                  ? null
                  : (v) {
                      _expanded = v;
                      _refresh();
                    },
            ),
          ],
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_error!),
          ),
        const SizedBox(height: 24),
        Container(
          decoration: BoxDecoration(
            color: p.canvas,
            border: Border.all(color: p.borderStrong),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: LayoutBuilder(
              builder: (context, box) {
                final count = _pattern!.measures.single.notes.fold<int>(
                  0,
                  (a, n) =>
                      a +
                      (_expanded &&
                              n.roll != null &&
                              n.roll!.kind.name != 'buzz'
                          ? n.roll!.strokeCountFor(n.musicalDuration)
                          : 1),
                );
                final width = math.max(box.maxWidth, 180 + count * 48.0);
                final staff = StaffPainter(
                  pattern: _pattern!,
                  palette: p,
                  voicing: StaffVoicing.linear,
                  showTempoMarks: false,
                  singleMeasureWidth: width / StaffPainter.scale - 72,
                );
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Semantics(
                    label: '${_selected!.name} notation with sticking',
                    image: true,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: Size(width, StaffPainter.height),
                        painter: staff,
                        foregroundPainter: _RudimentPlayhead(
                          staff,
                          _tick,
                          p.textPrimary,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'R / L = right / left hand · small r / l = grace strokes',
          style: TextStyle(color: p.textSecondary, fontSize: 12),
        ),
        const SizedBox(height: 8),
        Text(
          _selected!.number == 4
              ? 'Buzz roll: alternating pressed strokes with decaying rebounds. The Z is not a measured-roll subdivision.'
              : 'Accents, sticking and grace strokes follow the reference. Start slowly and keep the strokes even.',
          style: TextStyle(color: p.textSecondary, fontSize: 13, height: 1.5),
        ),
        const SizedBox(height: 22),
        Wrap(
          spacing: 16,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: () {
                _stop();
                (widget.onOpenCopy ??
                    (copy) => Navigator.of(context).pop(copy))(
                  DrumPattern(
                    id: IdFactory.next('project'),
                    name: _selected!.name,
                    tempo: _tempo,
                    kitInstrumentIds: const ['snare'],
                    measures: _pattern!.measures,
                    createdAt: DateTime.now(),
                    modifiedAt: DateTime.now(),
                  ),
                );
              },
              icon: const Icon(Icons.edit_note),
              label: const Text('Open copy in editor'),
            ),
          ],
        ),
      ],
    ),
  );
}

class _RudimentPlayhead extends CustomPainter {
  _RudimentPlayhead(this.staff, this.tick, this.color) : super(repaint: tick);
  final StaffPainter staff;
  final ValueNotifier<double?> tick;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final t = tick.value;
    if (t == null) return;
    final x = staff.xForTimelineTick(t);
    canvas.drawLine(
      Offset(x, 50),
      Offset(x, 210),
      Paint()
        ..color = color.withValues(alpha: .65)
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(_RudimentPlayhead old) =>
      old.staff != staff || old.color != color;
}
