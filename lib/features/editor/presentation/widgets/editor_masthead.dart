import '../../../projects/presentation/project_actions.dart';

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../app/widgets/studio_brand.dart';
import '../../../../core/utilities/platform_shortcuts.dart';
import '../../../../core/widgets/app_icon_button.dart';
import '../../../../core/widgets/app_toolbar.dart';
import '../../domain/entities/measure.dart';
import '../../domain/entities/time_signature.dart';
import '../controllers/editor_state.dart';

/// Title bar: product identity, current chart, and global history actions.
class EditorMasthead extends StatelessWidget {
  const EditorMasthead({
    super.key,
    required this.state,
    required this.onUndo,
    required this.onRedo,
    required this.onShowHelp,
  });

  final EditorState state;
  final VoidCallback onUndo;
  final VoidCallback onRedo;
  final VoidCallback onShowHelp;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final StudioPalette palette = theme.extension<StudioPalette>()!;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool compact = constraints.maxWidth < 600;
        final bool showTitle = constraints.maxWidth >= 660;
        return AppToolbar(
          height: compact ? 60 : 82,
          color: Colors.transparent,
          child: Row(
            children: <Widget>[
              if (compact)
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: StudioBrand(showSubtitle: false),
                  ),
                )
              else
                const StudioBrand(),
              if (showTitle) ...<Widget>[
                const SizedBox(width: AppSpacing.xl),
                Container(width: 1, height: 20, color: palette.border),
                const SizedBox(width: AppSpacing.xl),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        state.pattern.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 13,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _metaLine(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: StudioTypography.overline(
                          palette,
                          color: palette.textDisabled,
                        ).copyWith(fontSize: 10, letterSpacing: 0.7),
                      ),
                    ],
                  ),
                ),
              ] else if (!compact)
                const Spacer(),
              const ProjectActions(),
              AppIconButton(
                icon: Icons.undo_rounded,
                tooltip: 'Undo (${PlatformShortcuts.undo})',
                onPressed: state.canUndo ? onUndo : null,
                size: compact ? 36 : 46,
              ),
              const SizedBox(width: AppSpacing.xs),
              AppIconButton(
                icon: Icons.redo_rounded,
                tooltip: 'Redo (${PlatformShortcuts.redo})',
                onPressed: state.canRedo ? onRedo : null,
                size: compact ? 36 : 38,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                child: Container(width: 1, height: 18, color: palette.border),
              ),
              AppIconButton(
                icon: Icons.help_outline_rounded,
                tooltip: 'Help and shortcuts',
                onPressed: onShowHelp,
                size: compact ? 36 : 38,
              ),
            ],
          ),
        );
      },
    );
  }

  String _metaLine() {
    final Set<TimeSignature> signatures = state.pattern.measures
        .map((Measure m) => m.timeSignature)
        .toSet();
    final String meter = signatures.length == 1
        ? signatures.first.label
        : 'Variable meter';
    final String measures =
        '${state.pattern.measureCount} ${state.pattern.measureCount == 1 ? 'measure' : 'measures'}';
    return '$measures  ·  ${state.pattern.tempo} BPM  ·  $meter';
  }
}
