import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../domain/entities/musical_time.dart';

/// Compact tempo stepper. The numeral itself is the affordance for direct BPM
/// entry, which avoids forcing a long press sequence to reach extreme tempos.
class TempoControl extends StatelessWidget {
  const TempoControl({
    super.key,
    required this.tempo,
    required this.onChanged,
    required this.palette,
    this.pulseIntensity = 0,
  });

  final int tempo;
  final ValueChanged<int> onChanged;
  final StudioPalette palette;
  final double pulseIntensity;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      height: 38,
      decoration: BoxDecoration(
        gradient: pulseIntensity <= 0
            ? null
            : LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: <Color>[
                  Colors.transparent,
                  palette.textPrimary.withValues(alpha: pulseIntensity * 0.025),
                  palette.textPrimary.withValues(alpha: pulseIntensity * 0.10),
                  palette.textPrimary.withValues(alpha: pulseIntensity * 0.22),
                  palette.textPrimary.withValues(alpha: pulseIntensity * 0.36),
                  palette.textPrimary.withValues(alpha: pulseIntensity * 0.22),
                  palette.textPrimary.withValues(alpha: pulseIntensity * 0.10),
                  palette.textPrimary.withValues(alpha: pulseIntensity * 0.025),
                  Colors.transparent,
                ],
                stops: const <double>[
                  0,
                  0.10,
                  0.23,
                  0.36,
                  0.5,
                  0.64,
                  0.77,
                  0.90,
                  1,
                ],
              ),
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(AppRadii.sm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _StepButton(
            icon: Icons.remove_rounded,
            tooltip: 'Decrease tempo',
            enabled: tempo > MusicalTime.minTempo,
            onPressed: () => onChanged(tempo - 1),
            palette: palette,
          ),
          Container(width: 1, height: 16, color: palette.gridSecondary),
          Listener(
            onPointerSignal: (PointerSignalEvent event) {
              if (event is! PointerScrollEvent) return;
              GestureBinding.instance.pointerSignalResolver.register(event, (
                PointerSignalEvent resolvedEvent,
              ) {
                if (resolvedEvent is! PointerScrollEvent) return;
                final int direction = resolvedEvent.scrollDelta.dy < 0 ? 1 : -1;
                onChanged(
                  (tempo + direction)
                      .clamp(MusicalTime.minTempo, MusicalTime.maxTempo)
                      .toInt(),
                );
              });
            },
            child: Tooltip(
              message: 'Scroll to adjust · click to set tempo',
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () async {
                    final int? next = await showTempoDialog(
                      context,
                      initialTempo: tempo,
                    );
                    if (next != null) onChanged(next);
                  },
                  borderRadius: BorderRadius.circular(AppRadii.xs),
                  hoverColor: palette.hoverOverlay,
                  child: SizedBox(
                    width: context.isCompact ? 58 : 72,
                    height: 36,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          'TEMPO',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 7.5,
                            letterSpacing: 0.9,
                            height: 1.1,
                            color: palette.textSecondary,
                          ),
                        ),
                        Text(
                          '$tempo',
                          style: StudioTypography.figure(
                            palette,
                            size: 13,
                          ).copyWith(height: 1.15),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Container(width: 1, height: 16, color: palette.gridSecondary),
          _StepButton(
            icon: Icons.add_rounded,
            tooltip: 'Increase tempo',
            enabled: tempo < MusicalTime.maxTempo,
            onPressed: () => onChanged(tempo + 1),
            palette: palette,
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onPressed,
    required this.palette,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onPressed;
  final StudioPalette palette;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          hoverColor: palette.hoverOverlay,
          focusColor: palette.selectedOverlay,
          borderRadius: BorderRadius.circular(AppRadii.xs),
          child: SizedBox(
            width: 32,
            height: 36,
            child: Icon(
              icon,
              size: 16,
              color: enabled ? palette.textSecondary : palette.textDisabled,
            ),
          ),
        ),
      ),
    );
  }
}

Future<int?> showTempoDialog(
  BuildContext context, {
  required int initialTempo,
}) {
  return showDialog<int>(
    context: context,
    barrierColor: Theme.of(context).colorScheme.scrim,
    builder: (BuildContext context) => _TempoDialog(initialTempo: initialTempo),
  );
}

class _TempoDialog extends StatefulWidget {
  const _TempoDialog({required this.initialTempo});

  final int initialTempo;

  @override
  State<_TempoDialog> createState() => _TempoDialogState();
}

class _TempoDialogState extends State<_TempoDialog> {
  late final TextEditingController _controller;
  late int _value;
  final List<DateTime> _tapTimes = <DateTime>[];
  String? _error;

  @override
  void initState() {
    super.initState();
    _value = widget.initialTempo;
    _controller = TextEditingController(text: '$_value');
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _controller.text.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _tapTempo() {
    final now = DateTime.now();
    if (_tapTimes.isNotEmpty &&
        now.difference(_tapTimes.last) > const Duration(seconds: 2)) {
      _tapTimes
        ..clear()
        ..add(now);
      setState(() => _error = null);
      return;
    }

    _tapTimes.add(now);
    if (_tapTimes.length > 5) _tapTimes.removeAt(0);
    if (_tapTimes.length < 2) {
      setState(() => _error = null);
      return;
    }

    var totalMilliseconds = 0;
    for (var i = 1; i < _tapTimes.length; i++) {
      totalMilliseconds += _tapTimes[i]
          .difference(_tapTimes[i - 1])
          .inMilliseconds;
    }
    final intervalCount = _tapTimes.length - 1;
    if (totalMilliseconds <= 0) return;
    final next = (60000 * intervalCount / totalMilliseconds).round();
    setState(() {
      if (next < MusicalTime.minTempo || next > MusicalTime.maxTempo) {
        _error =
            'Tap between ${MusicalTime.minTempo} and ${MusicalTime.maxTempo} BPM.';
      } else {
        _value = next;
        _error = null;
        _controller.text = '$next';
        _controller.selection = TextSelection.collapsed(
          offset: _controller.text.length,
        );
      }
    });
  }

  void _onTextChanged(String text) {
    final int? parsed = int.tryParse(text);
    setState(() {
      if (parsed == null ||
          parsed < MusicalTime.minTempo ||
          parsed > MusicalTime.maxTempo) {
        _error =
            'Enter a tempo from ${MusicalTime.minTempo} to ${MusicalTime.maxTempo}.';
      } else {
        _error = null;
        _value = parsed;
      }
    });
  }

  void _apply() {
    final int? parsed = int.tryParse(_controller.text);
    if (parsed == null ||
        parsed < MusicalTime.minTempo ||
        parsed > MusicalTime.maxTempo) {
      setState(() {
        _error =
            'Enter a tempo from ${MusicalTime.minTempo} to ${MusicalTime.maxTempo}.';
      });
      return;
    }
    Navigator.of(context).pop(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return AppDialog(
      eyebrow: 'Tempo',
      title: 'Set the pocket',
      description: 'Tempo is shared by every measure in this pattern.',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TextField(
            controller: _controller,
            autofocus: false,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(3),
            ],
            style: StudioTypography.figure(
              context.studio,
              size: 26,
            ).copyWith(letterSpacing: -0.8),
            decoration: InputDecoration(
              suffixText: 'BPM',
              errorText: _error,
              helperText: '${MusicalTime.minTempo}–${MusicalTime.maxTempo} BPM',
            ),
            onChanged: _onTextChanged,
            onSubmitted: (_) => _apply(),
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton.icon(
              onPressed: _tapTempo,
              icon: const Icon(Icons.touch_app_outlined, size: 18),
              label: Text(
                _tapTimes.length < 2
                    ? 'Tap Tempo'
                    : 'Tap Tempo  ·  $_value BPM',
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Tap a few times at the desired pace',
            style: theme.textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      actions: <Widget>[
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          label: 'Set tempo',
          variant: AppButtonVariant.primary,
          onPressed: _error == null ? _apply : null,
        ),
      ],
    );
  }
}
