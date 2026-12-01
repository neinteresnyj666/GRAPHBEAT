import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_spacing.dart';
import '../../../app/widgets/studio_brand.dart';
import '../../../core/utilities/studio_commands.dart';
import '../../../core/widgets/app_menu_anchor.dart';
import '../../../core/widgets/app_toolbar.dart';
import '../../editor/presentation/widgets/measure_time_menu.dart';
import '../data/metronome_presets_stub.dart'
    if (dart.library.js_interop) '../data/metronome_presets_web.dart';
import '../domain/metronome_program.dart';
import 'metronome_visuals.dart';
import 'standalone_metronome_controller.dart';

class StandaloneMetronomeScreen extends ConsumerStatefulWidget {
  const StandaloneMetronomeScreen({
    super.key,
    this.onBack,
    this.active = true,
    this.onSettings,
  });

  final VoidCallback? onBack, onSettings;
  final bool active;

  @override
  ConsumerState<StandaloneMetronomeScreen> createState() =>
      _StandaloneMetronomeScreenState();
}

class _StandaloneMetronomeScreenState
    extends ConsumerState<StandaloneMetronomeScreen>
    with SingleTickerProviderStateMixin {
  final _inputFocus = FocusNode();
  final _tempoFocus = FocusNode();
  final _tempoText = TextEditingController();
  final _motion = ValueNotifier<double?>(null);
  final _stage = ValueNotifier<int>(0);
  final _readout = ValueNotifier((
    tick: 0.0,
    audible: false,
    seconds: 0,
    bpm: 90.0,
    stage: 0,
  ));
  late final Ticker _frame = createTicker(_animate);
  final Map<String, Map<String, dynamic>> _presets = {};
  String? _presetName;
  bool _focusView = false;
  List<MetronomeStage>? _mapBeforeAuto;
  double _dragTempo = 0;

  StandaloneMetronomeController get _controller =>
      ref.read(standaloneMetronomeProvider.notifier);

  void _focusAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.active) _inputFocus.requestFocus();
    });
  }

  @override
  void initState() {
    super.initState();
    _focusAfterFrame();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.onSettings != null) {
        try {
          final saved = readMetronomePresets();
          if (saved != null) {
            final data = jsonDecode(saved) as Map<String, dynamic>;
            _presets.addAll(
              (data['presets'] as Map<String, dynamic>).map(
                (key, value) => MapEntry(key, value as Map<String, dynamic>),
              ),
            );
            final selected = data['selected'] as String?;
            if (_presets[selected] case final preset?) {
              _controller.loadPreset(preset);
              setState(() => _presetName = selected);
            }
          }
        } catch (_) {
          _presetName = null;
        }
      }
      unawaited(_controller.warmUp());
    });
  }

  @override
  void didUpdateWidget(StandaloneMetronomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) _focusAfterFrame();
    if (oldWidget.active && !widget.active) {
      _inputFocus.unfocus();
      if (_frame.isActive) _frame.stop();
      _motion.value = null;
    }
  }

  void _animate(Duration _) {
    final state = ref.read(standaloneMetronomeProvider);
    final audible = widget.active && state.playing
        ? _controller.readAudibleFrame()
        : null;
    final tick = audible?.tick ?? state.tick;
    final bar = state.timeSignature.measureTicks;
    _motion.value = state.visualBeat ? audible?.tick : null;
    final stage = _controller.stageAt(
      state.completed ? math.max(0, tick - .001) : tick,
    );
    _stage.value = stage;
    _readout.value = (
      tick: (tick ~/ bar) * bar.toDouble(),
      audible: audible != null,
      seconds: (_controller.pausedElapsed + (audible?.seconds ?? 0)).floor(),
      bpm: (_controller.tempoAt(tick) * 10).round() / 10,
      stage: stage,
    );
  }

  @override
  void dispose() {
    _frame.dispose();
    _motion.dispose();
    _stage.dispose();
    _readout.dispose();
    _tempoText.dispose();
    _tempoFocus.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _back() {
    if (_focusView) {
      setState(() => _focusView = false);
      _focusAfterFrame();
    } else {
      _controller.stop();
      (widget.onBack ?? () => Navigator.of(context).maybePop())();
    }
  }

  static String _bpm(double tempo) =>
      tempo.toStringAsFixed(tempo == tempo.roundToDouble() ? 0 : 1);

  void _applyTempo(String value) {
    final tempo = num.tryParse(value.replaceAll(',', '.'));
    if (tempo != null) _controller.setTempo(tempo);
    _inputFocus.requestFocus();
  }

  void _training(MetronomeTraining value, {bool visualOnly = false}) =>
      _controller.setTraining(value, visualOnly: visualOnly);

  bool get _saved =>
      _presetName != null &&
      jsonEncode(_presets[_presetName]) == jsonEncode(_controller.savePreset());

  void _persist() => writeMetronomePresets(
    jsonEncode({'selected': _presetName, 'presets': _presets}),
  );

  Future<void> _savePreset() async {
    var name = _presetName ?? '';
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save preset'),
        content: TextFormField(
          initialValue: name,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Preset name'),
          onChanged: (value) => name = value,
          onFieldSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, name.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (!mounted || result == null || result.isEmpty) return;
    try {
      final preset = _controller.savePreset();
      final next = {..._presets, result: preset};
      writeMetronomePresets(jsonEncode({'selected': result, 'presets': next}));
      setState(() {
        _presetName = result;
        _presets[result] = preset;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Local storage is unavailable.')),
        );
      }
    }
    _focusAfterFrame();
  }

  void _load(String name) {
    if (_presets[name] case final preset?) {
      _controller.loadPreset(preset);
      setState(() => _presetName = name);
      try {
        _persist();
      } catch (_) {}
    } else {
      final current = _controller.savePreset();
      current['tempo'] = 90;
      current['tempoUnit'] = 0;
      current['meter'] = [4, 4];
      current['pulses'] = [0, 1, 1, 1];
      current['mode'] = 0;
      current['swing'] = .5;
      current['training'] =
          (name == 'Internal time workout'
                  ? MetronomeTraining.workout
                  : const MetronomeTraining())
              .toJson();
      _controller.loadPreset(
        jsonDecode(jsonEncode(current)) as Map<String, dynamic>,
      );
      setState(() => _presetName = null);
    }
    _focusAfterFrame();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(standaloneMetronomeProvider);
    final playing = widget.active && state.playing;
    if (playing && !_frame.isActive) _frame.start();
    if (!playing && _frame.isActive) _frame.stop();
    if (!playing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_frame.isActive) _animate(Duration.zero);
      });
    }
    if (!_tempoFocus.hasFocus) {
      final value = _bpm(state.tempo);
      if (_tempoText.text != value) _tempoText.text = value;
    }
    final palette = context.studio;
    return PopScope<void>(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _controller.stop();
      },
      child: Focus(
        key: const ValueKey('metronome-keyboard'),
        focusNode: _inputFocus,
        canRequestFocus: widget.active,
        onKeyEvent: (_, event) {
          if (!widget.active || event is! KeyDownEvent) {
            return KeyEventResult.ignored;
          }
          if (_tempoFocus.hasFocus ||
              FocusManager.instance.primaryFocus?.context?.widget
                  is EditableText) {
            return KeyEventResult.ignored;
          }
          if (event.logicalKey == LogicalKeyboardKey.escape) {
            _back();
            return KeyEventResult.handled;
          }
          if (event.logicalKey == StudioCommands.keys['play']) {
            unawaited(_controller.togglePlayback());
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.keyT &&
              !HardwareKeyboard.instance.isControlPressed &&
              !HardwareKeyboard.instance.isMetaPressed &&
              !HardwareKeyboard.instance.isAltPressed) {
            _controller.tapTempo();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Scaffold(
          backgroundColor: palette.background,
          body: SafeArea(
            child: Column(
              children: [
                _header(),
                _presetBar(state),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, bounds) {
                      final compact = bounds.maxWidth < 1040;
                      final totalHeight = math.max(0.0, bounds.maxHeight - 22);
                      final mapHeight = state.training.map
                          ? (totalHeight * .30).clamp(190.0, 255.0)
                          : 0.0;
                      final mainHeight = math.max(
                        475.0,
                        totalHeight - mapHeight - (mapHeight > 0 ? 10 : 0),
                      );
                      if (_focusView) {
                        return Padding(
                          padding: const EdgeInsets.all(12),
                          child: _panel(_centre(state, true)),
                        );
                      }
                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                        child: Column(
                          children: [
                            _panel(
                              compact
                                  ? Column(
                                      children: [
                                        SizedBox(
                                          height: 435,
                                          child: _centre(state, false),
                                        ),
                                        Divider(
                                          height: 1,
                                          color: palette.border,
                                        ),
                                        _rhythm(state),
                                        Divider(
                                          height: 1,
                                          color: palette.border,
                                        ),
                                        _session(state),
                                      ],
                                    )
                                  : SizedBox(
                                      height: mainHeight,
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          SizedBox(
                                            width: bounds.maxWidth * .226,
                                            child: SingleChildScrollView(
                                              child: _rhythm(state),
                                            ),
                                          ),
                                          VerticalDivider(
                                            width: 1,
                                            color: palette.border,
                                          ),
                                          Expanded(
                                            child: _centre(state, false),
                                          ),
                                          VerticalDivider(
                                            width: 1,
                                            color: palette.border,
                                          ),
                                          SizedBox(
                                            width: bounds.maxWidth * .228,
                                            child: SingleChildScrollView(
                                              child: _session(state),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                            ),
                            if (state.training.map) ...[
                              const SizedBox(height: 10),
                              SizedBox(
                                height: mapHeight,
                                child: _panel(_map(state)),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
                _statusBar(state),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _panel(Widget child) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border.all(color: context.studio.border),
      borderRadius: BorderRadius.circular(9),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xff171715), Color(0xff10100f), Color(0xff151513)],
      ),
    ),
    child: child,
  );

  Widget _header() => AppToolbar(
    height: 82,
    padding: const EdgeInsets.symmetric(horizontal: 20),
    color: Colors.transparent,
    child: Row(
      children: [
        const Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: StudioBrand(
                title: 'METRONOME',
                subtitle: 'PRECISE RHYTHM. ALWAYS.',
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.xl),
        Container(width: 1, height: 22, color: context.studio.border),
        const SizedBox(width: AppSpacing.lg),
        StudioReturnButton(onPressed: _back),
      ],
    ),
  );

  Widget _presetBar(StandaloneMetronomeState state) => Container(
    height: 43,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: context.studio.border)),
    ),
    child: Row(
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width > 550 ? 240 : 145,
          ),
          child: _menu(
            _presetName ??
                (state.training.map ? 'Internal time workout' : 'Basic click'),
            _presetNames,
            (name) => name,
            _load,
          ),
        ),
        if (_saved && MediaQuery.sizeOf(context).width > 540) ...[
          const SizedBox(width: 12),
          const Icon(Icons.check, size: 15),
          const SizedBox(width: 5),
          const Text('Saved', style: TextStyle(fontSize: 12)),
        ],
        const Spacer(),
        if (widget.onSettings case final openSettings?) ...[
          _icon(Icons.settings_outlined, 'Settings', openSettings),
          if (MediaQuery.sizeOf(context).width > 500)
            _button('Save preset', _savePreset)
          else
            _icon(Icons.save_outlined, 'Save preset', _savePreset),
        ],
        const SizedBox(width: 12),
        _button(_focusView ? 'Exit Focus' : 'Focus', () {
          setState(() => _focusView = !_focusView);
          _focusAfterFrame();
        }, icon: _focusView ? Icons.fullscreen_exit : Icons.fullscreen),
      ],
    ),
  );

  List<String> get _presetNames => <String>{
    'Basic click',
    'Internal time workout',
    ..._presets.keys,
  }.toList();

  Widget _label(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 10,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.4,
    ),
  );

  Widget _section(String text, [Widget? trailing]) =>
      Row(children: [_label(text), const Spacer(), ?trailing]);

  Widget _line() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Divider(height: 1, color: context.studio.border),
  );

  Widget _row(String name, Widget trailing) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(child: Text(name, style: const TextStyle(fontSize: 12))),
        trailing,
      ],
    ),
  );

  Widget _menu<T>(
    String value,
    List<T> choices,
    String Function(T) label,
    ValueChanged<T>? change,
  ) => AppMenuAnchor(
    menuChildren: [
      for (final item in choices)
        MenuItemButton(
          onPressed: change == null ? null : () => change(item),
          child: Text(label(item)),
        ),
    ],
    builder: (_, controller, _) => _button(
      value,
      change == null
          ? null
          : () => controller.isOpen ? controller.close() : controller.open(),
      trailing: Icons.expand_more,
    ),
  );

  Widget _button(
    String text,
    VoidCallback? onTap, {
    IconData? icon,
    IconData? trailing,
    bool selected = false,
    double height = 28,
    String? tooltip,
  }) {
    final palette = context.studio;
    return Tooltip(
      message: tooltip ?? '',
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: Size(0, height),
          maximumSize: const Size.fromWidth(245),
          padding: const EdgeInsets.symmetric(horizontal: 9),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: selected ? palette.background : palette.textPrimary,
          backgroundColor: selected
              ? palette.textPrimary
              : const Color(0xff1a1a18),
          side: BorderSide(
            color: selected ? palette.textPrimary : const Color(0xff53514b),
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                text,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              Icon(trailing, size: 15),
            ],
          ],
        ),
      ),
    );
  }

  Widget _icon(
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool prominent = false,
  }) => IconButton(
    tooltip: label,
    onPressed: onTap,
    iconSize: prominent ? 24 : 18,
    style: IconButton.styleFrom(
      fixedSize: Size(prominent ? 55 : 36, prominent ? 36 : 32),
      foregroundColor: prominent
          ? context.studio.background
          : context.studio.textPrimary,
      backgroundColor: prominent
          ? context.studio.textPrimary
          : Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    icon: Icon(icon),
  );

  Widget _switch(bool value, ValueChanged<bool> change, String label) =>
      SizedBox(
        width: 40,
        height: 23,
        child: Semantics(
          label: label,
          child: FittedBox(
            child: Switch(value: value, onChanged: change),
          ),
        ),
      );

  Widget _slider(double value, ValueChanged<double> change) => SliderTheme(
    data: SliderTheme.of(context).copyWith(
      trackHeight: 3,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
    ),
    child: Slider(value: value, onChanged: change),
  );

  Widget _rhythm(StandaloneMetronomeState state) {
    final t = state.training;
    const divisions = ['♩', '♪', '3♫', '♬'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(17, 12, 14, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _section('RHYTHM'),
          const SizedBox(height: 5),
          _row(
            'Time signature',
            _button(
              state.timeSignature.label,
              () => showMeasureTimeMenu(
                context: context,
                globalPosition: Offset.zero,
                selected: state.timeSignature,
                onSelected: _controller.setTimeSignature,
              ),
              trailing: Icons.expand_more,
            ),
          ),
          _row(
            'Subdivision',
            Wrap(
              spacing: 4,
              children: [
                for (final mode in MetronomeClickMode.values)
                  _button(
                    divisions[mode.index],
                    () => _controller.setMode(mode),
                    selected: mode == state.mode,
                    tooltip: mode.label,
                  ),
              ],
            ),
          ),
          _row(
            'Accent pattern',
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 143),
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (var i = 0; i < state.pulses.length; i++)
                    _button(
                      switch (state.pulses[i]) {
                        MetronomePulse.quiet => '${i + 1}·',
                        MetronomePulse.silent => '–',
                        _ => '${i + 1}',
                      },
                      () => _controller.toggleAccent(i),
                      selected: state.pulses[i] == MetronomePulse.accent,
                      tooltip: 'Pulse ${i + 1} · ${state.pulses[i].name}',
                    ),
                ],
              ),
            ),
          ),
          if (state.timeSignature.denominator == 8)
            Text(
              state.pulseLengths
                  .map(
                    (ticks) =>
                        ticks ~/ state.timeSignature.denominatorUnitTicks,
                  )
                  .join(' + '),
              style: TextStyle(
                fontSize: 11,
                color: context.studio.textSecondary,
              ),
            ),
          if (state.mode.parts.isEven && !t.poly)
            _row(
              'Swing',
              _menu(
                '${(state.swing * 100).round()}%',
                [50, 55, 60, 67, 70, 75],
                (v) => '$v%',
                (v) => _controller.setSwing(v / 100),
              ),
            ),
          _line(),
          _section(
            'POLYRHYTHM',
            _switch(
              t.poly,
              (v) => _training(t.copyWith(poly: v)),
              'Polyrhythm',
            ),
          ),
          const SizedBox(height: 4),
          _row(
            'Ratio',
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _menu<int>(
                  '${t.a}',
                  [for (var i = 2; i <= 12; i++) i],
                  (v) => '$v',
                  t.poly ? (v) => _training(t.copyWith(a: v)) : null,
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Text(':'),
                ),
                _menu<int>(
                  '${t.b}',
                  [for (var i = 2; i <= 12; i++) i],
                  (v) => '$v',
                  t.poly ? (v) => _training(t.copyWith(b: v)) : null,
                ),
              ],
            ),
          ),
          Text(
            'Reference: B = ${state.tempoUnit.label.toLowerCase()}',
            style: TextStyle(fontSize: 11, color: context.studio.textSecondary),
          ),
          const SizedBox(height: 7),
          Row(
            children: [
              SizedBox(
                width: 92,
                child: _button(
                  'Rings',
                  t.poly
                      ? () =>
                            _training(t.copyWith(grid: false), visualOnly: true)
                      : null,
                  selected: t.poly && !t.grid,
                ),
              ),
              const SizedBox(width: 4),
              SizedBox(
                width: 92,
                child: _button(
                  'Grid',
                  t.poly
                      ? () =>
                            _training(t.copyWith(grid: true), visualOnly: true)
                      : null,
                  selected: t.poly && t.grid,
                ),
              ),
            ],
          ),
          _line(),
          if (t.poly) ...[
            _section('VOICES'),
            _voice(t, true),
            _voice(t, false),
            _line(),
          ],
          _section('OUTPUT'),
          if (!t.poly)
            _row(
              'Click sound',
              _menu(
                state.sound.label,
                MetronomeSound.values,
                (value) => value.label,
                _controller.setSound,
              ),
            ),
          Row(
            children: [
              const Icon(Icons.volume_up_outlined, size: 17),
              Expanded(child: _slider(state.volume, _controller.setVolume)),
              Text(
                '${(state.volume * 100).round()}%',
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static const _voiceSounds = {
    'woodblock': 'Woodblock',
    'low-click': 'Low click',
    'metronome': 'Classic',
    'kick': 'Kick',
    'snare': 'Snare',
    'closed-hi-hat': 'Hi-hat',
  };

  Widget _voice(MetronomeTraining t, bool a) {
    final sample = a ? t.aSample : t.bSample;
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        children: [
          InkWell(
            onTap: () => _editVoice(t, a),
            borderRadius: BorderRadius.circular(4),
            child: Tooltip(
              message: a ? 'Voice A settings' : 'Voice B settings',
              child: Row(
                children: [
                  if (a)
                    Transform.rotate(
                      angle: math.pi / 4,
                      child: const Icon(Icons.square, size: 11),
                    )
                  else
                    const Icon(Icons.circle_outlined, size: 14),
                  const SizedBox(width: 6),
                  Text(a ? 'A' : 'B', style: const TextStyle(fontSize: 12)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          _menu(
            _voiceSounds[sample] ?? sample,
            _voiceSounds.keys.toList(),
            (value) => _voiceSounds[value]!,
            (value) => _training(
              a ? t.copyWith(aSample: value) : t.copyWith(bSample: value),
            ),
          ),
          Expanded(
            child: _slider(
              a ? t.aGain : t.bGain,
              (v) => _controller.setVoiceGain(a, v),
            ),
          ),
          _button(
            'M',
            () => _controller.setVoiceEnabled(a, solo: false),
            selected: a ? t.aMute : t.bMute,
            tooltip: 'Mute voice ${a ? 'A' : 'B'}',
          ),
          const SizedBox(width: 3),
          _button(
            'S',
            () => _controller.setVoiceEnabled(a, solo: true),
            selected: a ? t.aSolo : t.bSolo,
            tooltip: 'Solo voice ${a ? 'A' : 'B'}',
          ),
        ],
      ),
    );
  }

  Future<void> _editVoice(MetronomeTraining t, bool a) async {
    var pan = a ? t.aPan : t.bPan;
    var accent = a ? t.aAccent : t.bAccent;
    final apply = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(a ? 'Voice A' : 'Voice B'),
          content: SizedBox(
            width: 305,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  pan == 0
                      ? 'Pan · Center'
                      : 'Pan · ${pan < 0 ? 'L' : 'R'} ${(pan.abs() * 100).round()}%',
                ),
                Slider(
                  value: pan,
                  min: -1,
                  max: 1,
                  divisions: 20,
                  onChanged: (v) => update(() => pan = v),
                ),
                _row(
                  'Accent cycle start',
                  _switch(
                    accent,
                    (v) => update(() => accent = v),
                    'Accent cycle start',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    if (mounted && apply == true) _controller.setVoiceOptions(a, pan, accent);
  }

  Widget _session(StandaloneMetronomeState state) {
    final t = state.training;
    return Padding(
      padding: const EdgeInsets.fromLTRB(17, 9, 15, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _section(
            'SESSION',
            _icon(Icons.edit_outlined, 'Edit session', () => _editSession(t)),
          ),
          _sessionTime(state),
          const SizedBox(height: 5),
          _row(
            'Count-in',
            _menu(
              t.countIn == 0
                  ? 'Off'
                  : '${t.countIn} bar${t.countIn == 1 ? '' : 's'}',
              [0, 1, 2, 4],
              (v) => v == 0 ? 'Off' : '$v bar${v == 1 ? '' : 's'}',
              (v) => _training(t.copyWith(countIn: v)),
            ),
          ),
          _row(
            'Finish',
            _menu(
              t.finish == MetronomeFinish.exact ? 'Exact time' : 'End of bar',
              MetronomeFinish.values,
              (v) => v == MetronomeFinish.exact ? 'Exact time' : 'End of bar',
              (v) => _training(t.copyWith(finish: v)),
            ),
          ),
          _line(),
          _section(
            'TEMPO',
            _menu(
              t.map ? (t.autoTempo ? 'AUTO' : 'MAP') : 'MANUAL',
              ['Manual', 'Auto Tempo', 'Tempo Map'],
              (v) => v,
              (v) {
                if (v == 'Auto Tempo') {
                  _editRamp(state);
                  return;
                }
                _training(
                  t.copyWith(
                    map: v == 'Tempo Map',
                    autoTempo: false,
                    stages: t.autoTempo
                        ? _mapBeforeAuto ?? MetronomeStage.workout
                        : t.stages,
                  ),
                );
              },
            ),
          ),
          ValueListenableBuilder(
            valueListenable: _readout,
            builder: (context, value, _) {
              final index = value.stage.clamp(0, t.stages.length - 1);
              final stage = t.stages[index];
              final next = index + 1 < t.stages.length
                  ? t.stages[index + 1]
                  : null;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_bpm(value.bpm)} BPM',
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (t.map)
                    _row(
                      next == null ? stage.name : 'Next: ${_stageTempo(next)}',
                      _button(
                        t.autoTempo ? 'Edit ramp' : 'Edit stage',
                        t.autoTempo
                            ? () => _editRamp(state)
                            : () => _editStage(index),
                      ),
                    )
                  else
                    _row(
                      'Tempo unit',
                      _menu(
                        state.tempoUnit.label,
                        MetronomeTempoUnit.values,
                        (v) => v.label,
                        _controller.setTempoUnit,
                      ),
                    ),
                  if (t.map)
                    Text(
                      '${stage.name} · ${stage.bars} bars',
                      style: TextStyle(
                        fontSize: 11,
                        color: context.studio.textSecondary,
                      ),
                    ),
                ],
              );
            },
          ),
          _line(),
          _section(
            'GAP TRAINING',
            _switch(
              t.gap,
              (v) => _training(t.copyWith(gap: v)),
              'Gap training',
            ),
          ),
          _row(
            'Play',
            _menu<int>(
              '${t.on} bars',
              [1, 2, 3, 4, 6, 8, 12, 16],
              (v) => '$v bars',
              t.gap ? (v) => _training(t.copyWith(on: v)) : null,
            ),
          ),
          _row(
            'Mute',
            _menu<int>(
              '${t.off} bars',
              [1, 2, 3, 4, 6, 8, 12, 16],
              (v) => '$v bars',
              t.gap ? (v) => _training(t.copyWith(off: v)) : null,
            ),
          ),
          const SizedBox(height: 5),
          ValueListenableBuilder(
            valueListenable: _readout,
            builder: (context, frame, _) {
              final phase =
                  (frame.tick ~/ state.timeSignature.measureTicks) %
                  (t.on + t.off);
              return Center(
                child: Wrap(
                  spacing: 11,
                  runSpacing: 4,
                  children: [
                    for (var i = 0; i < t.on + t.off; i++)
                      Container(
                        width: 15,
                        height: 15,
                        decoration: BoxDecoration(
                          color: i < t.on
                              ? context.studio.textPrimary.withValues(
                                  alpha: t.gap && i == phase ? 1 : .58,
                                )
                              : null,
                          border: Border.all(
                            color: t.gap && i == phase
                                ? context.studio.textPrimary
                                : context.studio.textSecondary,
                          ),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 5),
          if (t.gap)
            _row(
              'Pattern',
              _menu(
                t.gapStyle.label,
                MetronomeGapStyle.values,
                (v) => v.label,
                (v) => _training(t.copyWith(gapStyle: v)),
              ),
            ),
          if (t.gap && t.poly)
            _row(
              'Apply to',
              _menu(
                t.gapTarget.label,
                MetronomeGapTarget.values,
                (v) => v.label,
                (v) => _training(t.copyWith(gapTarget: v)),
              ),
            ),
          if (t.gap && t.gapStyle == MetronomeGapStyle.random)
            _row(
              'Sequence ${t.seed}',
              _button(
                'New seed',
                () => _training(t.copyWith(seed: t.seed + 1)),
              ),
            ),
          _row(
            'Visual guide',
            _menu(
              _guide(t.guide),
              MetronomeVisualGuide.values,
              _guide,
              (v) => _training(t.copyWith(guide: v), visualOnly: true),
            ),
          ),
        ],
      ),
    );
  }

  static String _guide(MetronomeVisualGuide value) => switch (value) {
    MetronomeVisualGuide.full => 'Full pulse',
    MetronomeVisualGuide.barOnly => 'Bar only',
    MetronomeVisualGuide.hidden => 'Hidden during gap',
  };

  static String _stageTempo(MetronomeStage stage) => stage.from == stage.to
      ? '${_bpm(stage.from)} BPM'
      : '${_bpm(stage.from)} → ${_bpm(stage.to)} BPM';

  Widget _sessionTime(
    StandaloneMetronomeState state, {
    bool focus = false,
  }) => ValueListenableBuilder(
    valueListenable: _readout,
    builder: (context, frame, _) {
      final t = state.training;
      final end = _controller.endTick;
      final seconds = frame.seconds;
      final length = end == null ? null : _controller.elapsedAt(end).ceil();
      final bars = frame.tick ~/ state.timeSignature.measureTicks;
      final time = length == null || state.completed
          ? seconds
          : math.max(0, length - seconds);
      final value = t.unit == MetronomeSessionUnit.bars
          ? '${state.completed ? bars : math.max(0, t.length - bars)} bars'
          : '${(time ~/ 60).toString().padLeft(2, '0')}:${(time % 60).toString().padLeft(2, '0')}';
      final caption = state.completed
          ? 'SESSION COMPLETE · $bars BARS'
          : state.playing && !frame.audible
          ? 'COUNT-IN'
          : length == null
          ? 'ELAPSED'
          : t.unit == MetronomeSessionUnit.minutes
          ? 'REMAINING · ${t.length}:00 LIMIT'
          : 'REMAINING';
      return Column(
        crossAxisAlignment: focus
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: focus ? 38 : 32,
              fontWeight: FontWeight.w600,
              height: 1.03,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 4),
          _label(caption),
          if (length != null && !focus)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                  minHeight: 5,
                  value: (seconds / math.max(1, length)).clamp(0, 1),
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget _centre(StandaloneMetronomeState state, bool focus) {
    final t = state.training;
    final palette = context.studio;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: focus ? 22 : 8),
      child: Column(
        children: [
          ValueListenableBuilder(
            valueListenable: _readout,
            builder: (context, frame, _) {
              final size = focus ? 96.0 : 68.0;
              final index = frame.stage.clamp(0, t.stages.length - 1);
              final bpmStyle = TextStyle(
                fontFamily: 'Playfair Display',
                fontSize: size,
                height: 1.05,
                fontWeight: FontWeight.w600,
                letterSpacing: -2,
                fontFeatures: const [
                  FontFeature.liningFigures(),
                  FontFeature.tabularFigures(),
                ],
              );
              return Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _tempoUnitMenu(state),
                      const SizedBox(width: 10),
                      if (t.map)
                        Text(_bpm(frame.bpm), style: bpmStyle)
                      else
                        Flexible(
                          child: SizedBox(
                            width: size * 3,
                            child: GestureDetector(
                              onVerticalDragStart: (_) =>
                                  _dragTempo = state.tempo,
                              onVerticalDragUpdate: (event) {
                                _dragTempo = (_dragTempo - event.delta.dy * .35)
                                    .clamp(10.0, 400.0);
                                _controller.setTempo(_dragTempo);
                              },
                              child: TextField(
                                key: const ValueKey('metronome-tempo'),
                                controller: _tempoText,
                                focusNode: _tempoFocus,
                                textAlign: TextAlign.center,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(
                                    RegExp(r'[0-9.,]'),
                                  ),
                                ],
                                style: bpmStyle,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  filled: false,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  contentPadding: EdgeInsets.zero,
                                ),
                                onSubmitted: _applyTempo,
                                onTapOutside: (_) {
                                  if (_tempoFocus.hasFocus) {
                                    _applyTempo(_tempoText.text);
                                  }
                                },
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(width: 12),
                      const Text(
                        'BPM',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  _label(
                    t.map
                        ? 'TEMPO MAP · ${t.stages[index].name.toUpperCase()}'
                        : 'MANUAL TEMPO',
                  ),
                ],
              );
            },
          ),
          Expanded(
            child: Center(
              child: MetronomePulseDisplay(
                state: state,
                phase: _motion,
                quietBar: _controller.isQuietBar,
                reducedMotion: MediaQuery.disableAnimationsOf(context),
                large: focus,
              ),
            ),
          ),
          if (t.poly)
            Text(
              'A ${t.a} pulses   /   B ${t.b} pulses',
              style: TextStyle(fontSize: 12, color: palette.textSecondary),
            ),
          const SizedBox(height: 6),
          SizedBox(
            width: 310,
            height: 25,
            child: MetronomeBarStrip(
              phase: _motion,
              state: state,
              quietBar: _controller.isQuietBar,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 4,
            children: [
              _transportIcon(Icons.stop_rounded, 'Stop', _controller.stop),
              _transportIcon(
                state.playing || state.busy
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                state.playing || state.busy
                    ? 'Pause'
                    : state.completed
                    ? 'Repeat'
                    : 'Play',
                _controller.togglePlayback,
                prominent: true,
              ),
              _button('TAP', _controller.tapTempo, height: 33),
              _transportIcon(
                Icons.remove,
                'Decrease tempo',
                () => t.map
                    ? _controller.setSpeed((t.speed - 5).clamp(25, 200))
                    : _controller.setTempo(
                        state.tempo -
                            (HardwareKeyboard.instance.isShiftPressed ? 5 : 1),
                      ),
              ),
              _transportIcon(
                Icons.add,
                'Increase tempo',
                () => t.map
                    ? _controller.setSpeed((t.speed + 5).clamp(25, 200))
                    : _controller.setTempo(
                        state.tempo +
                            (HardwareKeyboard.instance.isShiftPressed ? 5 : 1),
                      ),
              ),
              if (!t.map) ...[
                _button(
                  '÷2',
                  () => _controller.setTempo(state.tempo / 2),
                  height: 33,
                ),
                _button(
                  '×2',
                  () => _controller.setTempo(state.tempo * 2),
                  height: 33,
                ),
              ],
            ],
          ),
          const SizedBox(height: 3),
          ValueListenableBuilder(
            valueListenable: _readout,
            builder: (context, frame, _) {
              final bar = frame.tick ~/ state.timeSignature.measureTicks + 1;
              final current = t.map ? (bar - 1) % t.totalBars + 1 : bar;
              final position = t.map
                  ? 'Bar ${state.completed ? t.totalBars : current} / ${t.totalBars}'
                  : 'Bar $current';
              return Text(
                '$position     Space  ${state.playing ? 'Pause' : 'Play'}',
                style: TextStyle(fontSize: 11, color: palette.textSecondary),
              );
            },
          ),
          if (state.tapEstimate case final estimate?)
            _button(
              t.map
                  ? 'Use ${_bpm(estimate)} BPM in stage'
                  : state.playing
                  ? 'Apply ${_bpm(estimate)} BPM next bar'
                  : '≈ ${_bpm(estimate)} BPM',
              t.map
                  ? () => _editStage(_readout.value.stage, suggested: estimate)
                  : _controller.applyTap,
            ),
          if (state.queuedTempo case final queued?)
            Text(
              '${_bpm(queued)} BPM next bar',
              style: TextStyle(color: palette.textSecondary, fontSize: 11),
            ),
          if (focus) ...[
            const SizedBox(height: 15),
            _sessionTime(state, focus: true),
          ],
        ],
      ),
    );
  }

  Widget _tempoUnitMenu(StandaloneMetronomeState state) => AppMenuAnchor(
    menuChildren: [
      for (final unit in MetronomeTempoUnit.values)
        MenuItemButton(
          onPressed: () => _controller.setTempoUnit(unit),
          child: Text(unit.label),
        ),
    ],
    builder: (_, controller, _) => TextButton(
      onPressed: () =>
          controller.isOpen ? controller.close() : controller.open(),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        minimumSize: const Size(35, 38),
        foregroundColor: context.studio.textPrimary,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Tooltip(
        message: 'Tempo unit: ${state.tempoUnit.label}',
        child: Text(
          switch (state.tempoUnit) {
            MetronomeTempoUnit.quarter => '♩',
            MetronomeTempoUnit.eighth => '♪',
            MetronomeTempoUnit.dottedQuarter => '♩·',
          },
          style: const TextStyle(
            fontSize: 41,
            height: 1.0,
            fontWeight: FontWeight.w400,
          ),
        ),
      ),
    ),
  );

  Widget _transportIcon(
    IconData icon,
    String label,
    VoidCallback action, {
    bool prominent = false,
  }) => Semantics(
    label: label,
    button: true,
    child: Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: OutlinedButton(
        onPressed: action,
        style: OutlinedButton.styleFrom(
          minimumSize: Size(prominent ? 65 : 42, prominent ? 38 : 32),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          side: BorderSide(
            color: prominent
                ? context.studio.textPrimary
                : const Color(0xff77746d),
          ),
          backgroundColor: prominent
              ? context.studio.textPrimary
              : const Color(0xff1a1918),
          foregroundColor: prominent
              ? context.studio.background
              : context.studio.textPrimary,
        ),
        child: Icon(icon, size: prominent ? 23 : 17),
      ),
    ),
  );

  Widget _map(StandaloneMetronomeState state) {
    final t = state.training;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(13, 5, 10, 5),
          child: Row(
            children: [
              _label(t.autoTempo ? 'AUTO TEMPO' : 'TEMPO MAP'),
              const SizedBox(width: 10),
              if (MediaQuery.sizeOf(context).width > 550)
                Text(
                  '${t.totalBars} bars',
                  style: TextStyle(
                    color: context.studio.textSecondary,
                    fontSize: 12,
                  ),
                ),
              const Spacer(),
              _menu(
                '${t.speed}%',
                [25, 40, 50, 60, 70, 80, 90, 100, 110, 125, 150, 200],
                (v) => 'Speed $v%',
                _controller.setSpeed,
              ),
              const SizedBox(width: 5),
              _button(
                '↻',
                () => _training(t.copyWith(repeat: !t.repeat)),
                selected: t.repeat,
                tooltip: 'Loop program',
              ),
              const SizedBox(width: 5),
              _button(
                'Add stage',
                t.stages.length < 24 ? () => _editStage(t.stages.length) : null,
                icon: Icons.add,
              ),
            ],
          ),
        ),
        Divider(height: 1, color: context.studio.border),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: TempoMapPlot(state: state, phase: _motion),
          ),
        ),
        SizedBox(
          height: 49,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(38, 0, 38, 7),
            child: LayoutBuilder(
              builder: (context, bounds) => ValueListenableBuilder(
                valueListenable: _stage,
                builder: (context, frame, _) => ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (var i = 0; i < t.stages.length; i++)
                      SizedBox(
                        width: math.max(
                          100,
                          bounds.maxWidth * t.stages[i].bars / t.totalBars,
                        ),
                        child: GestureDetector(
                          onDoubleTap: () => _editStage(i),
                          onSecondaryTap: () => _editStage(i),
                          child: OutlinedButton(
                            onPressed: () => _controller.chooseStage(i),
                            style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4),
                              ),
                              backgroundColor: frame == i
                                  ? const Color(0xff302f2b)
                                  : const Color(0xff1a1918),
                              side: BorderSide(
                                color: frame == i
                                    ? context.studio.textSecondary
                                    : context.studio.border,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                              ),
                            ),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t.stages[i].name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${t.stages[i].bars} bars · ${_stageTempo(t.stages[i])}'
                                    '${t.stages[i].off > 0 ? ' / ${t.stages[i].on} on · ${t.stages[i].off} off' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: context.studio.textSecondary,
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
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _statusBar(StandaloneMetronomeState state) => Container(
    constraints: const BoxConstraints(minHeight: 29),
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: context.studio.border)),
    ),
    child: Row(
      children: [
        const Icon(Icons.circle, size: 7),
        const SizedBox(width: 6),
        _label(_saved ? 'SAVED LOCALLY' : 'METRONOME'),
        Expanded(
          child: Text(
            state.error ??
                (state.busy
                    ? 'Preparing audio…'
                    : state.playing
                    ? 'Playing'
                    : 'Audio ready'),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: state.error == null
                  ? context.studio.textSecondary
                  : context.studio.error,
            ),
          ),
        ),
        Text(state.timeSignature.label, style: const TextStyle(fontSize: 11)),
      ],
    ),
  );

  Future<void> _editRamp(StandaloneMetronomeState state) async {
    final t = state.training;
    var from = t.autoTempo ? t.stages.first.from : 70.0;
    var to = t.autoTempo ? t.stages.last.to : 110.0;
    var step = 3.0;
    var interval = 8;
    var seconds = false;
    var shape = MetronomeRampShape.steps;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Auto Tempo'),
          content: SizedBox(
            width: 350,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _number(
                    'Start BPM',
                    _bpm(from),
                    (v) => from = (double.tryParse(v) ?? from).clamp(10, 400),
                  ),
                  _number(
                    'Target BPM',
                    _bpm(to),
                    (v) => to = (double.tryParse(v) ?? to).clamp(10, 400),
                  ),
                  _number(
                    'BPM per step',
                    _bpm(step),
                    (v) => step = (double.tryParse(v) ?? step).clamp(1, 100),
                  ),
                  _row(
                    'Interval unit',
                    _menu(
                      seconds ? 'Seconds' : 'Bars',
                      [false, true],
                      (v) => v ? 'Seconds' : 'Bars',
                      (v) => update(() => seconds = v),
                    ),
                  ),
                  _number(
                    seconds ? 'Interval in seconds' : 'Interval in bars',
                    '$interval',
                    (v) =>
                        interval = (int.tryParse(v) ?? interval).clamp(1, 128),
                  ),
                  if (seconds)
                    const Text('Changes land at the next bar boundary.'),
                  _row(
                    'Shape',
                    _menu(
                      shape.label,
                      MetronomeRampShape.values,
                      (v) => v.label,
                      (v) => update(() => shape = v),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || result != true) return;
    if (!t.autoTempo) _mapBeforeAuto = t.stages;
    final stages = compileMetronomeRamp(
      from: from,
      to: to,
      step: step,
      interval: interval,
      bySeconds: seconds,
      barTicks: state.timeSignature.measureTicks,
      unitTicks: state.tempoUnit.ticks,
      shape: shape,
    );
    _training(
      t.copyWith(
        map: true,
        autoTempo: true,
        speed: 100,
        stages: stages,
        repeat: shape == MetronomeRampShape.repeat,
      ),
    );
  }

  Future<void> _editSession(MetronomeTraining t) async {
    var unit = t.unit;
    var length = t.length;
    final result = await showDialog<MetronomeTraining>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, adjust) => AlertDialog(
          title: const Text('Session'),
          content: SizedBox(
            width: 300,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _row(
                  'Duration',
                  _menu(
                    unit.name,
                    MetronomeSessionUnit.values,
                    (v) => v.name,
                    (v) => adjust(() => unit = v),
                  ),
                ),
                if (unit != MetronomeSessionUnit.free)
                  TextFormField(
                    initialValue: '$length',
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: unit == MetronomeSessionUnit.minutes
                          ? 'Minutes'
                          : 'Bars',
                    ),
                    onChanged: (v) =>
                        length = (int.tryParse(v) ?? t.length).clamp(1, 120),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                t.copyWith(unit: unit, length: length),
              ),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    if (mounted && result != null) _training(result);
  }

  Future<void> _editStage(int index, {double? suggested}) async {
    final t = ref.read(standaloneMetronomeProvider).training;
    final adding = index >= t.stages.length;
    final original = adding
        ? const MetronomeStage('New stage', 8, 90, 90)
        : t.stages[index];
    var name = original.name,
        bars = original.bars,
        on = original.on,
        off = original.off;
    var from = suggested ?? original.from, to = suggested ?? original.to;
    var parts = original.parts;
    MetronomeStage draft() => MetronomeStage(
      name.trim().isEmpty ? original.name : name.trim(),
      bars,
      from,
      to,
      parts: parts,
      on: on,
      off: off,
    );
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, adjust) => AlertDialog(
          title: Text(adding ? 'Add stage' : 'Edit stage'),
          content: SizedBox(
            width: 345,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    initialValue: name,
                    decoration: const InputDecoration(labelText: 'Stage name'),
                    onChanged: (v) => name = v,
                  ),
                  _number(
                    'Bars',
                    '$bars',
                    (v) =>
                        bars = (int.tryParse(v) ?? original.bars).clamp(1, 128),
                  ),
                  _number(
                    'Start BPM',
                    _bpm(from),
                    (v) => from = (double.tryParse(v) ?? original.from).clamp(
                      10,
                      400,
                    ),
                  ),
                  _number(
                    'End BPM',
                    _bpm(to),
                    (v) =>
                        to = (double.tryParse(v) ?? original.to).clamp(10, 400),
                  ),
                  _row(
                    'Subdivision',
                    _menu(
                      parts == null
                          ? 'Inherit'
                          : MetronomeClickMode.values[parts! - 1].label,
                      [0, 1, 2, 3, 4],
                      (v) => v == 0
                          ? 'Inherit'
                          : MetronomeClickMode.values[v - 1].label,
                      (v) => adjust(() => parts = v == 0 ? null : v),
                    ),
                  ),
                  _number(
                    'Gap: bars on (0 to inherit)',
                    '$on',
                    (v) => on = (int.tryParse(v) ?? 0).clamp(0, 32),
                  ),
                  _number(
                    'Gap: bars off (0 to inherit)',
                    '$off',
                    (v) => off = (int.tryParse(v) ?? 0).clamp(0, 32),
                  ),
                  if (!adding)
                    Wrap(
                      spacing: 5,
                      children: [
                        TextButton(
                          onPressed: index > 0
                              ? () => Navigator.pop(context, 'left')
                              : null,
                          child: const Text('Move left'),
                        ),
                        TextButton(
                          onPressed: index + 1 < t.stages.length
                              ? () => Navigator.pop(context, 'right')
                              : null,
                          child: const Text('Move right'),
                        ),
                        TextButton(
                          onPressed: t.stages.length < 24
                              ? () => Navigator.pop(context, 'duplicate')
                              : null,
                          child: const Text('Duplicate'),
                        ),
                        TextButton(
                          onPressed: t.stages.length > 1
                              ? () => Navigator.pop(context, 'delete')
                              : null,
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, 'apply'),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || result == null) return;
    final stages = [...t.stages];
    switch (result) {
      case 'apply':
        if (adding) {
          stages.add(draft());
        } else {
          stages[index] = draft();
        }
      case 'delete':
        stages.removeAt(index);
      case 'duplicate':
        stages.insert(index + 1, draft());
      case 'left':
        stages.insert(index - 1, stages.removeAt(index));
      case 'right':
        stages.insert(index + 1, stages.removeAt(index));
    }
    _training(t.copyWith(stages: List.unmodifiable(stages)));
  }

  Widget _number(String label, String value, ValueChanged<String> changed) =>
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TextFormField(
          initialValue: value,
          onChanged: changed,
          decoration: InputDecoration(labelText: label, isDense: true),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
          ],
        ),
      );
}
