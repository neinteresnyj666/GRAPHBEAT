import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../playback/presentation/playback_controller.dart';

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/widgets/app_dropdown.dart';
import '../../../../core/widgets/app_toolbar.dart';
import '../../domain/entities/time_signature.dart';
import '../controllers/editor_state.dart';
import 'editor_choices.dart';
import 'tempo_control.dart';

/// Transport and musical settings; audio rendering lives in playback.
class EditorTransportBar extends ConsumerWidget {
  const EditorTransportBar({
    super.key,
    required this.state,
    required this.onTempoChanged,
    required this.onTimeSignatureChanged,
  });

  final EditorState state;
  final ValueChanged<int> onTempoChanged;
  final ValueChanged<TimeSignature> onTimeSignatureChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final StudioPalette palette = theme.extension<StudioPalette>()!;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool compact = constraints.maxWidth < 600;
        final bool showStats = constraints.maxWidth >= 780;
        return AppToolbar(
          height: compact ? 52 : 56,
          color: Colors.transparent,
          child: Row(
            children: <Widget>[
              IconButton(
                style: IconButton.styleFrom(
                  minimumSize: Size(compact ? 40 : 66, 38),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  side: BorderSide(color: palette.borderStrong),
                ),
                tooltip: ref.watch(playbackProvider).playing
                    ? 'Stop playback'
                    : 'Play pattern',
                onPressed: ref.read(playbackProvider.notifier).toggle,
                icon: Icon(
                  ref.watch(playbackProvider).playing ||
                          ref.watch(playbackProvider).busy
                      ? Icons.stop_rounded
                      : Icons.play_arrow_rounded,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              TempoControl(
                tempo: state.pattern.tempo,
                onChanged: onTempoChanged,
                palette: palette,
              ),
              const SizedBox(width: AppSpacing.sm),
              AppDropdown<TimeSignature>(
                value: state.selectedTimeSignature,
                items: EditorChoices.timeSignatures,
                onSelected: onTimeSignatureChanged,
                tooltip: 'Time signature for the selected measure',
                eyebrow: compact ? null : 'TIME',
                minWidth: 152,
              ),
              const Spacer(),
              if (showStats)
                Text(
                  '${state.pattern.totalNotes.toString().padLeft(2, '0')} HITS   ·   '
                  '${state.pattern.measureCount.toString().padLeft(2, '0')} MEASURES',
                  style: StudioTypography.overline(
                    palette,
                    color: palette.textSecondary,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
