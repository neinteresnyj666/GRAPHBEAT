import 'package:flutter/material.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../domain/entities/musical_time.dart';
import '../../domain/entities/tuplet_group.dart';

final class TupletSettings {
  const TupletSettings({
    required this.actualCount,
    required this.normalCount,
    required this.unitTicks,
    this.preserveDurations = false,
    this.beamPolicy = TupletBeamPolicy.automatic,
  });

  final int actualCount;
  final int normalCount;
  final int unitTicks;
  final bool preserveDurations;
  final TupletBeamPolicy beamPolicy;

  factory TupletSettings.fromGroup(TupletGroup group) => TupletSettings(
    actualCount: group.actualCount,
    normalCount: group.normalCount,
    unitTicks: group.normalUnitTicks,
    preserveDurations:
        group.durationPolicy == TupletDurationPolicy.preserveMemberValues,
    beamPolicy: group.beamPolicy,
  );
}

Future<TupletSettings?> showTupletDialog({
  required BuildContext context,
  TupletSettings? initial,
}) => showDialog<TupletSettings>(
  context: context,
  barrierColor: Theme.of(context).colorScheme.scrim,
  builder: (BuildContext context) => _TupletDialog(initial: initial),
);

class _TupletDialog extends StatefulWidget {
  const _TupletDialog({this.initial});

  final TupletSettings? initial;

  @override
  State<_TupletDialog> createState() => _TupletDialogState();
}

class _TupletDialogState extends State<_TupletDialog> {
  late int _actual = widget.initial?.actualCount ?? 3;
  late int _normal = widget.initial?.normalCount ?? 2;
  late int _unitTicks =
      widget.initial?.unitTicks ?? MusicalTime.ticksPerEighthNote;
  late bool _preserveDurations = widget.initial?.preserveDurations ?? false;
  late TupletBeamPolicy _beamPolicy =
      widget.initial?.beamPolicy ?? TupletBeamPolicy.automatic;

  static const List<(String, int)> _units = <(String, int)>[
    ('1/4', MusicalTime.ticksPerQuarterNote),
    ('1/8', MusicalTime.ticksPerEighthNote),
    ('1/16', MusicalTime.ticksPerSixteenthNote),
    ('1/32', MusicalTime.ticksPerThirtySecondNote),
  ];

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return AppDialog(
      eyebrow: 'RHYTHMIC GROUP',
      title: widget.initial == null ? 'Create tuplet' : 'Edit tuplet',
      description: widget.initial == null
          ? 'Fit a chosen number of notes into a regular span. Selected notes are snapped to the new slots.'
          : 'Change the ratio and note value. Group notes will be repositioned evenly.',
      maxWidth: 420,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _CountRow(
            label: 'ACTUAL NOTES',
            value: _actual,
            onChanged: (int value) => setState(() => _actual = value),
          ),
          const SizedBox(height: AppSpacing.md),
          _CountRow(
            label: 'NORMAL NOTES',
            value: _normal,
            onChanged: (int value) => setState(() => _normal = value),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('BASE NOTE VALUE', style: theme.textTheme.labelSmall),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              for (final (String label, int ticks) in _units)
                ChoiceChip(
                  label: Text(label),
                  selected: _unitTicks == ticks,
                  onSelected: (_) => setState(() => _unitTicks = ticks),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 46,
            child: CustomPaint(
              painter: _TupletSlotPreviewPainter(
                actualCount: _actual,
                color: theme.colorScheme.onSurfaceVariant,
                accent: theme.colorScheme.onSurface,
              ),
              child: const SizedBox.expand(),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          CheckboxListTile(
            value: _preserveDurations,
            onChanged: (bool? value) =>
                setState(() => _preserveDurations = value ?? false),
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Preserve selected note lengths'),
            subtitle: const Text('Create mixed values inside this group.'),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text('BEAMING', style: theme.textTheme.labelSmall),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            children: <Widget>[
              for (final TupletBeamPolicy policy in TupletBeamPolicy.values)
                ChoiceChip(
                  label: Text(_beamLabel(policy)),
                  selected: _beamPolicy == policy,
                  onSelected: (_) => setState(() => _beamPolicy = policy),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Center(
            child: Text(
              '$_actual notes  →  $_normal × ${_unitLabel(_unitTicks)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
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
          label: widget.initial == null ? 'Create group' : 'Update group',
          variant: AppButtonVariant.primary,
          onPressed: () => Navigator.of(context).pop(
            TupletSettings(
              actualCount: _actual,
              normalCount: _normal,
              unitTicks: _unitTicks,
              preserveDurations: _preserveDurations,
              beamPolicy: _beamPolicy,
            ),
          ),
        ),
      ],
    );
  }

  String _unitLabel(int ticks) => switch (ticks) {
    MusicalTime.ticksPerQuarterNote => 'quarter notes',
    MusicalTime.ticksPerEighthNote => 'eighth notes',
    MusicalTime.ticksPerSixteenthNote => 'sixteenth notes',
    _ => 'thirty-second notes',
  };

  String _beamLabel(TupletBeamPolicy policy) => switch (policy) {
    TupletBeamPolicy.automatic => 'Auto',
    TupletBeamPolicy.join => 'Join',
    TupletBeamPolicy.separate => 'Separate',
  };
}

class _TupletSlotPreviewPainter extends CustomPainter {
  const _TupletSlotPreviewPainter({
    required this.actualCount,
    required this.color,
    required this.accent,
  });

  final int actualCount;
  final Color color;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    const double sidePadding = 18;
    final double left = sidePadding;
    final double right = size.width - sidePadding;
    final double center = (left + right) / 2;
    const double bracketY = 9;
    const double bracketGap = 11;
    final Paint guide = Paint()
      ..color = color.withValues(alpha: .38)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(left, bracketY),
      Offset(center - bracketGap, bracketY),
      guide,
    );
    canvas.drawLine(
      Offset(center + bracketGap, bracketY),
      Offset(right, bracketY),
      guide,
    );
    canvas.drawLine(Offset(left, bracketY), Offset(left, bracketY + 5), guide);
    canvas.drawLine(
      Offset(right, bracketY),
      Offset(right, bracketY + 5),
      guide,
    );

    final TextPainter count = TextPainter(
      text: TextSpan(
        text: '$actualCount',
        style: TextStyle(
          color: accent,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    count.paint(canvas, Offset(center - count.width / 2, 1));

    const double railY = 32;
    final Paint rail = Paint()
      ..color = color.withValues(alpha: .48)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(left, railY), Offset(right, railY), rail);
    final Paint slot = Paint()
      ..color = accent.withValues(alpha: .9)
      ..style = PaintingStyle.fill;
    for (var index = 0; index < actualCount; index++) {
      final double x = left + (right - left) * (index + .5) / actualCount;
      canvas.drawLine(Offset(x, railY - 5), Offset(x, railY + 5), guide);
      final Path diamond = Path()
        ..moveTo(x, railY - 4)
        ..lineTo(x + 4, railY)
        ..lineTo(x, railY + 4)
        ..lineTo(x - 4, railY)
        ..close();
      canvas.drawPath(diamond, slot);
    }
  }

  @override
  bool shouldRepaint(_TupletSlotPreviewPainter oldDelegate) =>
      actualCount != oldDelegate.actualCount ||
      color != oldDelegate.color ||
      accent != oldDelegate.accent;
}

class _CountRow extends StatelessWidget {
  const _CountRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Expanded(child: Text(label, style: theme.textTheme.labelSmall)),
        _CountButton(
          icon: Icons.remove_rounded,
          onPressed: value > 1 ? () => onChanged(value - 1) : null,
        ),
        SizedBox(
          width: 44,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ),
        _CountButton(
          icon: Icons.add_rounded,
          onPressed: value < 32 ? () => onChanged(value + 1) : null,
        ),
      ],
    );
  }
}

class _CountButton extends StatelessWidget {
  const _CountButton({required this.icon, required this.onPressed});

  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onPressed,
    visualDensity: VisualDensity.compact,
    constraints: const BoxConstraints.tightFor(width: 36, height: 36),
    iconSize: 17,
    icon: Icon(icon),
  );
}
