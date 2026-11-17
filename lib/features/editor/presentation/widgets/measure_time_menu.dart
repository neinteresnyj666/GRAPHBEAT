import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../domain/entities/time_signature.dart';
import '../painters/staff_glyphs.dart';

/// Opens the time-signature picker in a centered dialog, matching the tempo
/// editor's modal interaction.
Future<void> showMeasureTimeMenu({
  required BuildContext context,
  required Offset globalPosition,
  required TimeSignature selected,
  required ValueChanged<TimeSignature> onSelected,
  VoidCallback? onNotation,
}) async {
  final TimeSignature? result = await showDialog<TimeSignature>(
    context: context,
    barrierColor: Theme.of(context).colorScheme.scrim,
    builder: (BuildContext context) => _TimeSignatureDialog(
      initialSelection: selected,
      onNotation: onNotation,
    ),
  );
  if (result != null) onSelected(result);
}

class _TimeSignatureDialog extends StatefulWidget {
  const _TimeSignatureDialog({required this.initialSelection, this.onNotation});
  final VoidCallback? onNotation;

  final TimeSignature initialSelection;

  @override
  State<_TimeSignatureDialog> createState() => _TimeSignatureDialogState();
}

class _TimeSignatureDialogState extends State<_TimeSignatureDialog> {
  static const List<int> _denominatorValues = <int>[1, 2, 4, 8, 16, 32];

  late TimeSignature _selected = widget.initialSelection;
  late int _numerator = widget.initialSelection.numerator;
  late int _denominator = widget.initialSelection.denominator;
  bool _customMode = false;

  void _changeNumerator(int delta) {
    setState(() => _numerator = (_numerator + delta).clamp(1, 32).toInt());
  }

  void _changeDenominator(int delta) {
    final int index = _denominatorValues.indexOf(_denominator);
    final int nextIndex = (index + delta)
        .clamp(0, _denominatorValues.length - 1)
        .toInt();
    setState(() => _denominator = _denominatorValues[nextIndex]);
  }

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    return AppDialog(
      eyebrow: _customMode ? 'CUSTOM' : 'MEASURE',
      title: _customMode ? 'Custom time signature' : 'Time signature',
      description: _customMode
          ? 'Set the number of beats and the note value.'
          : 'Choose a time signature for this measure.',
      maxWidth: 456,
      content: _customMode ? _buildCustomFields() : _buildPresets(palette),
      actions: <Widget>[
        if (widget.onNotation != null)
          AppButton(
            label: 'Notation',
            variant: AppButtonVariant.ghost,
            onPressed: () {
              Navigator.of(context).pop();
              widget.onNotation!();
            },
          ),
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        if (_customMode)
          AppButton(
            label: 'Presets',
            variant: AppButtonVariant.ghost,
            onPressed: () => setState(() => _customMode = false),
          ),
        AppButton(
          label: 'Set meter',
          variant: AppButtonVariant.primary,
          onPressed: _customMode
              ? () =>
                    Navigator.of(context)
                        .pop(TimeSignature(_numerator, _denominator))
              : () => Navigator.of(context).pop(_selected),
        ),
      ],
    );
  }

  Widget _buildPresets(StudioPalette palette) => Column(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Wrap(
        alignment: WrapAlignment.center,
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: <Widget>[
          for (final TimeSignature signature in TimeSignature.presets)
            _TimeSignatureOption(
              signature: signature,
              selected: signature == _selected,
              palette: palette,
              onTap: () => setState(() => _selected = signature),
            ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      AppButton(
        label: 'CUSTOM',
        icon: Icons.tune_rounded,
        variant: AppButtonVariant.secondary,
        onPressed: () => setState(() => _customMode = true),
      ),
    ],
  );

  Widget _buildCustomFields() => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      _MeterStepper(
        label: 'NUMERATOR',
        value: _numerator,
        palette: context.studio,
        onIncrease: _numerator < 32 ? () => _changeNumerator(1) : null,
        onDecrease: _numerator > 1 ? () => _changeNumerator(-1) : null,
      ),
      const SizedBox(width: AppSpacing.xl),
      _MeterStepper(
        label: 'DENOMINATOR',
        value: _denominator,
        palette: context.studio,
        onIncrease: _denominatorValues.last != _denominator
            ? () => _changeDenominator(1)
            : null,
        onDecrease: _denominatorValues.first != _denominator
            ? () => _changeDenominator(-1)
            : null,
      ),
    ],
  );
}

class _MeterStepper extends StatelessWidget {
  const _MeterStepper({
    required this.label,
    required this.value,
    required this.palette,
    required this.onIncrease,
    required this.onDecrease,
  });

  final String label;
  final int value;
  final StudioPalette palette;
  final VoidCallback? onIncrease;
  final VoidCallback? onDecrease;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Text(
        label,
        style: TextStyle(
          fontSize: 9,
          letterSpacing: .8,
          color: palette.textSecondary,
        ),
      ),
      IconButton(
        tooltip: 'Increase ${label.toLowerCase()}',
        onPressed: onIncrease,
        icon: const Icon(Icons.add_rounded),
      ),
      Container(
        width: 92,
        height: 60,
        decoration: BoxDecoration(
          color: palette.surface,
          border: Border.all(color: palette.borderStrong),
          borderRadius: BorderRadius.circular(AppRadii.md),
        ),
        child: CustomPaint(
          painter: _SingleMeterGlyphPainter(value, palette.textPrimary),
        ),
      ),
      IconButton(
        tooltip: 'Decrease ${label.toLowerCase()}',
        onPressed: onDecrease,
        icon: const Icon(Icons.remove_rounded),
      ),
    ],
  );
}

class _SingleMeterGlyphPainter extends CustomPainter {
  const _SingleMeterGlyphPainter(this.value, this.color);

  final int value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    StaffGlyphs.draw(
      canvas,
      StaffGlyphs.meter(value),
      Offset(size.width / 2, size.height / 2 + 2),
      color,
      size: 42,
    );
  }

  @override
  bool shouldRepaint(covariant _SingleMeterGlyphPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.color != color;
}

class _TimeSignatureOption extends StatefulWidget {
  const _TimeSignatureOption({
    required this.signature,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  final TimeSignature signature;
  final bool selected;
  final StudioPalette palette;
  final VoidCallback onTap;

  @override
  State<_TimeSignatureOption> createState() => _TimeSignatureOptionState();
}

class _TimeSignatureOptionState extends State<_TimeSignatureOption> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.signature.label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onHover: (hovered) {
            if (_hovered != hovered) setState(() => _hovered = hovered);
          },
          borderRadius: BorderRadius.circular(AppRadii.md),
          hoverColor: Colors.transparent,
          splashFactory: NoSplash.splashFactory,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: widget.selected
                  ? widget.palette.selectedOverlay
                  : _hovered
                  ? Color.alphaBlend(
                      widget.palette.hoverOverlay,
                      widget.palette.surface,
                    )
                  : widget.palette.surface,
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: Border.all(
                color: widget.selected
                    ? widget.palette.borderStrong
                    : widget.palette.border,
              ),
            ),
            child: CustomPaint(
              painter: _MeterGlyphPainter(
                signature: widget.signature,
                color: widget.palette.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MeterGlyphPainter extends CustomPainter {
  const _MeterGlyphPainter({required this.signature, required this.color});

  final TimeSignature signature;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double centerX = size.width / 2;
    final double centerY = size.height / 2;
    StaffGlyphs.draw(
      canvas,
      StaffGlyphs.meter(signature.numerator),
      Offset(centerX, centerY - 8),
      color,
      size: 30,
    );
    StaffGlyphs.draw(
      canvas,
      StaffGlyphs.meter(signature.denominator),
      Offset(centerX, centerY + 8),
      color,
      size: 30,
    );
  }

  @override
  bool shouldRepaint(covariant _MeterGlyphPainter oldDelegate) =>
      oldDelegate.signature != signature || oldDelegate.color != color;
}
