import '../../../../app/widgets/studio_brand.dart';

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utilities/platform_shortcuts.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_dialog.dart';

Future<void> showStudioHelp(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: Theme.of(context).colorScheme.scrim,
    builder: (BuildContext context) => const _StudioHelpDialog(),
  );
}

class _StudioHelpDialog extends StatelessWidget {
  const _StudioHelpDialog();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final StudioPalette palette = context.studio;

    return AppDialog(
      eyebrow: 'Reference',
      title: 'How to use Ostinato',
      description: 'A focused grid editor for writing drum grooves. Musical values are stored in ticks; zoom and scrolling never change the performance.',
      maxWidth: 480,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          LayoutBuilder(
            builder: (_, size) =>
                StudioBrand(showSubtitle: size.maxWidth >= 300),
          ),
          const SizedBox(height: 24),
          _SectionLabel(label: 'WRITE', palette: palette),
          const SizedBox(height: AppSpacing.sm),
          _HelpBullet(
            icon: Icons.add_rounded,
            text: 'Click or tap an empty cell to write a hit.',
            palette: palette,
          ),
          _HelpBullet(
            icon: Icons.ads_click_rounded,
            text: 'Click the ruler to position the paste cursor. Click an empty grid cell to add a hit; click an existing hit to remove it.',
            palette: palette,
          ),
          _HelpBullet(
            icon: Icons.mouse_outlined,
            text: 'In Sequencer edit mode, click the visible time-signature digits to change a measure. Right-click and drag to select notes.',
            palette: palette,
          ),
          _HelpBullet(
            icon: Icons.more_horiz_rounded,
            text: 'Right-click a measure on the Sheet to add or delete a measure.',
            palette: palette,
          ),
          const SizedBox(height: AppSpacing.lg),
          _SectionLabel(label: 'KEYBOARD', palette: palette),
          const SizedBox(height: AppSpacing.sm),
          _HelpBullet(
            icon: Icons.keyboard_rounded,
            text: 'Tab to a measure and press Enter to open it. In the sequencer, Tab to the grid, then press Enter to start keyboard editing. Move with arrows, toggle a hit with Enter or Space, and press Escape to leave the grid cursor.',
            palette: palette,
          ),
          _ShortcutRow(label: 'Undo', keys: PlatformShortcuts.undo),
          _ShortcutRow(label: 'Redo', keys: PlatformShortcuts.redo),
          _ShortcutRow(
            label: 'Delete selected notes',
            keys: PlatformShortcuts.delete,
          ),
          _ShortcutRow(label: 'Copy', keys: PlatformShortcuts.copy),
          _ShortcutRow(label: 'Cut', keys: PlatformShortcuts.cut),
          _ShortcutRow(label: 'Paste', keys: PlatformShortcuts.paste),
          _ShortcutRow(
            label: 'Clear selection',
            keys: PlatformShortcuts.deselect,
          ),
          const SizedBox(height: AppSpacing.lg),
          _SectionLabel(label: 'THIS BUILD', palette: palette),
          const SizedBox(height: AppSpacing.sm),
          _HelpBullet(
            icon: Icons.check_rounded,
            text: 'Notation, articulations, tempo, meter, and undo/redo work.',
            palette: palette,
            color: palette.success,
          ),
          _HelpBullet(
            icon: Icons.remove_rounded,
            text: 'Space plays/stops. Save stores the project locally. Use Projects for the library, JSON import/export, WAV, score PNG and vector PDF export.',
            palette: palette,
            color: palette.textDisabled,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Save before closing. Audio edits stop playback; press Play to hear the updated pattern. Loop boundaries may have a small device-dependent gap. File export is available on desktop/web. MIDI export is not included.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.textDisabled,
              fontSize: 10.5,
              height: 1.5,
            ),
          ),
        ],
      ),
      actions: <Widget>[
        AppButton(
          label: 'Back to score',
          variant: AppButtonVariant.primary,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label, required this.palette});

  final String label;
  final StudioPalette palette;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: StudioTypography.overline(palette, color: palette.textDisabled),
    );
  }
}

class _HelpBullet extends StatelessWidget {
  const _HelpBullet({
    required this.icon,
    required this.text,
    required this.palette,
    this.color,
  });

  final IconData icon;
  final String text;
  final StudioPalette palette;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 22,
            child: Icon(icon, size: 14, color: color ?? palette.textSecondary),
          ),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.textSecondary,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow({required this.label, required this.keys});

  final String label;
  final String keys;

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: palette.textSecondary),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: palette.canvas,
              borderRadius: BorderRadius.circular(AppRadii.xs),
              border: Border.all(color: palette.border),
            ),
            child: Text(
              keys,
              style: StudioTypography.figure(
                palette,
                size: 9.5,
              ).copyWith(color: palette.textPrimary, letterSpacing: 0.2),
            ),
          ),
        ],
      ),
    );
  }
}
