import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/instrument_mix.dart';
import '../../domain/entities/instrument_sample.dart';
import '../../../playback/domain/drum_samples.dart';
import '../../../playback/domain/pattern_audio.dart';
import '../../../projects/data/pattern_codec.dart';
import '../../presentation/controllers/editor_controller.dart';
import '../../presentation/controllers/editor_state.dart';

Future<void> showInstrumentMixer(
  BuildContext context, {
  required EditorState state,
  required EditorController controller,
}) => showDialog<void>(
  context: context,
  builder: (BuildContext context) =>
      _InstrumentMixerDialog(state: state, controller: controller),
);

final class _InstrumentMixerDialog extends StatefulWidget {
  const _InstrumentMixerDialog({required this.state, required this.controller});

  final EditorState state;
  final EditorController controller;

  @override
  State<_InstrumentMixerDialog> createState() => _InstrumentMixerDialogState();
}

final class _InstrumentMixerDialogState extends State<_InstrumentMixerDialog> {
  late Map<String, InstrumentMixSettings> _mix;
  late Map<String, InstrumentSample> _samples;
  String? _sampleError;
  String? _loadingSampleFor;

  @override
  void initState() {
    super.initState();
    _mix = Map<String, InstrumentMixSettings>.of(
      widget.state.pattern.instrumentMix,
    );
    _samples = Map<String, InstrumentSample>.of(
      widget.state.pattern.instrumentSamples,
    );
  }

  void _update(String id, InstrumentMixSettings settings) {
    setState(() {
      if (settings == InstrumentMixSettings.defaults) {
        _mix.remove(id);
      } else {
        _mix[id] = settings;
      }
    });
    widget.controller.setInstrumentMix(id, settings);
  }

  Future<void> _chooseSample(String instrumentId) async {
    setState(() {
      _sampleError = null;
      _loadingSampleFor = instrumentId;
    });
    try {
      final XFile? file = await openFile(
        acceptedTypeGroups: <XTypeGroup>[
          const XTypeGroup(label: 'WAV audio', extensions: <String>['wav']),
        ],
      );
      if (file == null || !mounted) return;
      if (await file.length() > PatternCodec.maxInstrumentSampleBytes) {
        throw const FormatException('WAV sample must be 2 MB or smaller.');
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > PatternCodec.maxInstrumentSampleBytes) {
        throw const FormatException('WAV must be 2 MB or smaller.');
      }
      final int otherSamples = _samples.entries
          .where((entry) => entry.key != instrumentId)
          .fold<int>(0, (sum, entry) => sum + entry.value.wavBytes.length);
      if (otherSamples + bytes.length > PatternCodec.maxProjectSampleBytes) {
        throw const FormatException(
          'Project samples are limited to 8 MB total.',
        );
      }
      // Validate and normalize the WAV now, so a malformed upload cannot make
      // a saved project fail later when playback is prepared.
      DrumSamples.decode(bytes, PatternAudio.sampleRate);
      final String filename = file.name.trim().isEmpty
          ? 'Custom WAV'
          : file.name.trim().substring(
              0,
              file.name.trim().length.clamp(0, 120),
            );
      final sample = InstrumentSample(
        name: filename,
        wavBase64: base64Encode(bytes),
      );
      setState(() {
        _samples[instrumentId] = sample;
        _sampleError = null;
      });
      widget.controller.setInstrumentSample(instrumentId, sample);
    } catch (error) {
      if (mounted) setState(() => _sampleError = error.toString());
    } finally {
      if (mounted) setState(() => _loadingSampleFor = null);
    }
  }

  void _resetSample(String instrumentId) {
    setState(() {
      _samples.remove(instrumentId);
      _sampleError = null;
    });
    widget.controller.setInstrumentSample(instrumentId, null);
  }

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    final List<String> instrumentIds =
        widget.state.pattern.effectiveKitInstrumentIds;
    return Dialog(
      backgroundColor: palette.surfaceElevated,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: palette.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'KIT MIXER',
                style: StudioTypography.overline(
                  palette,
                  color: palette.textSecondary,
                ).copyWith(letterSpacing: 1.1),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Balance the kit',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Track levels apply during playback and are saved with this project.',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: palette.textSecondary),
              ),
              const SizedBox(height: AppSpacing.md),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: instrumentIds.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    color: palette.border.withValues(alpha: .65),
                  ),
                  itemBuilder: (BuildContext context, int index) {
                    final String id = instrumentIds[index];
                    final DrumInstrument? instrument = DrumKit.byId(id);
                    if (instrument == null) return const SizedBox.shrink();
                    final InstrumentMixSettings mix =
                        _mix[id] ?? InstrumentMixSettings.defaults;
                    return _TrackMixRow(
                      instrument: instrument,
                      mix: mix,
                      sample: _samples[id],
                      loadingSample: _loadingSampleFor == id,
                      onChooseSample: () => _chooseSample(id),
                      onResetSample: () => _resetSample(id),
                      onChanged: (InstrumentMixSettings value) =>
                          _update(id, value),
                      onGestureStart: widget.controller.beginMixGesture,
                      onGestureEnd: widget.controller.endMixGesture,
                    );
                  },
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              if (_sampleError != null) ...<Widget>[
                Text(
                  _sampleError!,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: palette.error),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              Row(
                children: <Widget>[
                  TextButton.icon(
                    onPressed: () {
                      setState(_mix.clear);
                      widget.controller.resetInstrumentMix();
                    },
                    icon: const Icon(Icons.restart_alt_rounded, size: 17),
                    label: const Text('Reset mix'),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _TrackMixRow extends StatelessWidget {
  const _TrackMixRow({
    required this.instrument,
    required this.mix,
    required this.sample,
    required this.loadingSample,
    required this.onChooseSample,
    required this.onResetSample,
    required this.onChanged,
    required this.onGestureStart,
    required this.onGestureEnd,
  });

  final DrumInstrument instrument;
  final InstrumentMixSettings mix;
  final InstrumentSample? sample;
  final bool loadingSample;
  final VoidCallback onChooseSample;
  final VoidCallback onResetSample;
  final ValueChanged<InstrumentMixSettings> onChanged;
  final VoidCallback onGestureStart;
  final VoidCallback onGestureEnd;

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  instrument.name.toUpperCase(),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              _TrackToggle(
                label: 'M',
                tooltip: mix.muted
                    ? 'Unmute ${instrument.name}'
                    : 'Mute ${instrument.name}',
                active: mix.muted,
                onPressed: () => onChanged(mix.copyWith(muted: !mix.muted)),
              ),
              const SizedBox(width: AppSpacing.xs),
              _TrackToggle(
                label: 'S',
                tooltip: mix.solo
                    ? 'Unsolo ${instrument.name}'
                    : 'Solo ${instrument.name}',
                active: mix.solo,
                onPressed: () => onChanged(mix.copyWith(solo: !mix.solo)),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: <Widget>[
              Icon(
                sample == null ? Icons.audio_file_outlined : Icons.audio_file,
                size: 15,
                color: sample == null
                    ? palette.textDisabled
                    : palette.textSecondary,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  sample?.name ?? 'Built-in sample',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: palette.textSecondary),
                ),
              ),
              TextButton(
                onPressed: loadingSample ? null : onChooseSample,
                child: Text(loadingSample ? 'Loading…' : 'Choose WAV'),
              ),
              if (sample != null)
                IconButton(
                  tooltip: 'Use built-in sample',
                  visualDensity: VisualDensity.compact,
                  onPressed: onResetSample,
                  icon: const Icon(Icons.restart_alt_rounded, size: 17),
                ),
            ],
          ),
          Row(
            children: <Widget>[
              const SizedBox(width: 58),
              const Icon(Icons.volume_down_rounded, size: 16),
              Expanded(
                child: Slider(
                  min: 0,
                  max: 1.5,
                  divisions: 30,
                  value: mix.gain,
                  onChangeStart: (_) => onGestureStart(),
                  onChangeEnd: (_) => onGestureEnd(),
                  onChanged: (double value) =>
                      onChanged(mix.copyWith(gain: value)),
                ),
              ),
              SizedBox(
                width: 42,
                child: Text(
                  '${(mix.gain * 100).round()}%',
                  textAlign: TextAlign.right,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: palette.textSecondary,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Row(
            children: <Widget>[
              SizedBox(
                width: 58,
                child: Text(
                  'ACCENT',
                  style: StudioTypography.overline(
                    palette,
                    color: palette.textDisabled,
                  ).copyWith(fontSize: 9),
                ),
              ),
              const Icon(Icons.bolt_rounded, size: 15),
              Expanded(
                child: Slider(
                  min: 0,
                  max: 1.5,
                  divisions: 30,
                  value: mix.accentGain,
                  onChangeStart: (_) => onGestureStart(),
                  onChangeEnd: (_) => onGestureEnd(),
                  onChanged: (double value) =>
                      onChanged(mix.copyWith(accentGain: value)),
                ),
              ),
              SizedBox(
                width: 42,
                child: Text(
                  '${(mix.accentGain * 100).round()}%',
                  textAlign: TextAlign.right,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: palette.textSecondary,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

final class _TrackToggle extends StatelessWidget {
  const _TrackToggle({
    required this.label,
    required this.tooltip,
    required this.active,
    required this.onPressed,
  });

  final String label;
  final String tooltip;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(5),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 30,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? palette.surfaceInteractive : Colors.transparent,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: active ? palette.borderStrong : palette.border,
            ),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: active ? palette.textPrimary : palette.textSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}
