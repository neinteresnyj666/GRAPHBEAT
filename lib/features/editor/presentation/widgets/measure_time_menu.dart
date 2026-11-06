import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
}) async {
  final TimeSignature? result = await showDialog<TimeSignature>(
    context: context,
    barrierColor: Theme.of(context).colorScheme.scrim,
    builder: (BuildContext context) =>
        _TimeSignatureDialog(initialSelection: selected),
  );
  if (result != null) onSelected(result);
}

class _TimeSignatureDialog extends StatefulWidget {
  const _TimeSignatureDialog({required this.initialSelection});

  final TimeSignature initialSelection;

  @override
  State<_TimeSignatureDialog> createState() => _TimeSignatureDialogState();
}

class _TimeSignatureDialogState extends State<_TimeSignatureDialog> {
  late TimeSignature _selected = widget.initialSelection;
  late final TextEditingController _numeratorController = TextEditingController(
    text: '${widget.initialSelection.numerator}',
  );
  late int _denominator = widget.initialSelection.denominator;
  bool _customMode = false;

  int? get _customNumerator {
    final int? value = int.tryParse(_numeratorController.text);
    if (value == null || value < 1 || value > 32) return null;
    return value;
  }

  @override
  void dispose() {
    _numeratorController.dispose();
    super.dispose();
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
              ? _customNumerator == null
                    ? null
                    : () => Navigator.of(context)
                          .pop(TimeSignature(_customNumerator!, _denominator))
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
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Expanded(
        child: TextField(
          controller: _numeratorController,
          keyboardType: TextInputType.number,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(2),
          ],
          decoration: InputDecoration(
            labelText: 'Numerator',
            helperText: '1–32',
            errorText:
                _numeratorController.text.isEmpty || _customNumerator != null
                ? null
                : 'Enter 1–32',
          ),
          onChanged: (_) => setState(() {}),
        ),
      ),
      const SizedBox(width: AppSpacing.md),
      Expanded(
        child: DropdownButtonFormField<int>(
          initialValue: _denominator,
          decoration: const InputDecoration(labelText: 'Denominator'),
          items: <int>[1, 2, 4, 8, 16, 32]
              .map(
                (value) =>
                    DropdownMenuItem<int>(value: value, child: Text('$value')),
              )
              .toList(growable: false),
          onChanged: (value) {
            if (value != null) setState(() => _denominator = value);
          },
        ),
      ),
    ],
  );
}

class _TimeSignatureOption extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return Tooltip(
      message: signature.label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.md),
          hoverColor: palette.hoverOverlay,
          splashFactory: NoSplash.splashFactory,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: selected ? palette.selectedOverlay : palette.surface,
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: Border.all(
                color: selected ? palette.borderStrong : palette.border,
              ),
            ),
            child: CustomPaint(
              painter: _MeterGlyphPainter(
                signature: signature,
                color: palette.textPrimary,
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
