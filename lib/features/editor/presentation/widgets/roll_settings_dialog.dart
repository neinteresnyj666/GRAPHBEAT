import 'package:flutter/material.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../domain/entities/note.dart';

Future<RollSpec?> showRollSettingsDialog({
  required BuildContext context,
  required int maxDurationTicks,
  RollSpec? initial,
}) => showDialog<RollSpec>(
  context: context,
  barrierColor: Theme.of(context).colorScheme.scrim,
  builder: (BuildContext context) =>
      _RollSettingsDialog(maxDurationTicks: maxDurationTicks, initial: initial),
);

class _RollSettingsDialog extends StatefulWidget {
  const _RollSettingsDialog({required this.maxDurationTicks, this.initial});

  final int maxDurationTicks;
  final RollSpec? initial;

  @override
  State<_RollSettingsDialog> createState() => _RollSettingsDialogState();
}

class _RollSettingsDialogState extends State<_RollSettingsDialog> {
  late final int _maxCount = (widget.maxDurationTicks ~/ 40)
      .clamp(2, 128)
      .toInt();
  late RollKind _kind = widget.initial?.kind ?? RollKind.singleStroke;
  late StickingLead _lead = widget.initial?.lead ?? StickingLead.right;
  late bool _measured = widget.initial?.measured ?? true;
  late int _strokesPerQuarter = widget.initial?.strokesPerQuarter ?? 8;
  late int _count = (widget.initial?.strokeCount ?? 4)
      .clamp(2, _maxCount)
      .toInt();

  String _kindLabel(RollKind kind) => switch (kind) {
    RollKind.singleStroke => 'Single stroke',
    RollKind.doubleStroke => 'Double stroke',
    RollKind.tripleStroke => 'Triple stroke',
    RollKind.buzz => 'Buzz roll',
  };

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return AppDialog(
      eyebrow: 'ARTICULATION',
      title: 'Measured roll',
      description: 'Set the stroke pattern and how many hits fit the note.',
      maxWidth: 390,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text('TIMING', style: theme.textTheme.labelSmall),
          const SizedBox(height: AppSpacing.sm),
          SegmentedButton<bool>(
            segments: const <ButtonSegment<bool>>[
              ButtonSegment<bool>(value: true, label: Text('Measured')),
              ButtonSegment<bool>(value: false, label: Text('Free density')),
            ],
            selected: <bool>{_measured},
            onSelectionChanged: (Set<bool> values) =>
                setState(() => _measured = values.single),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('TYPE', style: theme.textTheme.labelSmall),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              for (final RollKind kind in RollKind.values)
                ChoiceChip(
                  label: Text(_kindLabel(kind)),
                  selected: _kind == kind,
                  onSelected: (_) => setState(() => _kind = kind),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_measured) ...<Widget>[
            Text('STROKES IN THIS NOTE', style: theme.textTheme.labelSmall),
            const SizedBox(height: AppSpacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                AppButton(
                  label: '−',
                  size: AppButtonSize.compact,
                  onPressed: _count > 2 ? () => setState(() => _count--) : null,
                ),
                SizedBox(
                  width: 96,
                  child: Text(
                    '$_count',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
                AppButton(
                  label: '+',
                  size: AppButtonSize.compact,
                  onPressed: _count < _maxCount
                      ? () => setState(() => _count++)
                      : null,
                ),
              ],
            ),
          ] else ...<Widget>[
            Text('STROKES PER QUARTER', style: theme.textTheme.labelSmall),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: <Widget>[
                for (final int density in const <int>[4, 6, 8, 12, 16, 24, 32])
                  ChoiceChip(
                    label: Text(_densityLabel(density)),
                    selected: _strokesPerQuarter == density,
                    onSelected: (_) =>
                        setState(() => _strokesPerQuarter = density),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'The roll follows the note duration; its stroke spacing follows this rate.',
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Text('LEAD HAND', style: theme.textTheme.labelSmall),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: <Widget>[
              for (final StickingLead lead in StickingLead.values)
                ChoiceChip(
                  label: Text(lead == StickingLead.right ? 'Right' : 'Left'),
                  selected: _lead == lead,
                  onSelected: (_) => setState(() => _lead = lead),
                ),
            ],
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
          label: 'Apply',
          variant: AppButtonVariant.primary,
          onPressed: _measured && widget.maxDurationTicks < 80
              ? null
              : () => Navigator.of(context).pop(
                  RollSpec(
                    kind: _kind,
                    strokeCount: _count,
                    lead: _lead,
                    measured: _measured,
                    strokesPerQuarter: _strokesPerQuarter,
                  ),
                ),
        ),
      ],
    );
  }

  String _densityLabel(int strokesPerQuarter) => switch (strokesPerQuarter) {
    4 => '16ths',
    6 => 'Triplet 16ths',
    8 => '32nds',
    12 => 'Triplet 32nds',
    16 => '64ths',
    24 => 'Triplet 64ths',
    _ => '128ths',
  };
}
