import 'package:flutter/material.dart';

import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../domain/entities/measure.dart';
import '../../domain/entities/musical_position.dart';
import '../../domain/entities/notation_settings.dart';

Future<NotationSettings?> showNotationSettings(
  BuildContext context,
  Measure measure,
) => showDialog<NotationSettings>(
  context: context,
  builder: (_) => _NotationDialog(measure: measure),
);

class _NotationDialog extends StatefulWidget {
  const _NotationDialog({required this.measure});
  final Measure measure;
  @override
  State<_NotationDialog> createState() => _NotationDialogState();
}

class _NotationDialogState extends State<_NotationDialog> {
  late final _groups = TextEditingController(
    text: widget.measure.notation.beatGroups.join('+'),
  );
  late bool _auto = widget.measure.notation.detectTuplets;
  late List<TupletHint> _tuplets = [...widget.measure.notation.tuplets];
  int _base = 480;
  int _start = 0;
  String? _error;
  @override
  void dispose() {
    _groups.dispose();
    super.dispose();
  }

  void _save() {
    try {
      final text = _groups.text.trim();
      final groups = text.isEmpty
          ? <int>[]
          : text.split('+').map((s) => int.parse(s.trim())).toList();
      final settings = widget.measure.notation.copyWith(
        beatGroups: List.unmodifiable(groups),
        detectTuplets: _auto,
        tuplets: List.unmodifiable(_tuplets),
      );
      settings.validate(widget.measure.timeSignature);
      Navigator.of(context).pop(settings);
    } catch (_) {
      setState(
        () => _error =
            'Groups must add up to ${widget.measure.timeSignature.numerator}; triplet ranges must not overlap.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final starts = [
      for (
        var t = 0;
        t + _base * 2 <= widget.measure.lengthTicks;
        t += _base * 2
      )
        t,
    ];
    return AppDialog(
      eyebrow: 'NOTATION',
      title: 'Rhythm interpretation',
      description: 'Saved for this measure. Independent of the input grid.',
      maxWidth: 520,
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _groups,
              decoration: InputDecoration(
                labelText: 'Beat grouping',
                hintText: 'Automatic, or e.g. 2+2+3 for 7/8',
                errorText: _error,
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Recognize triplets automatically'),
              value: _auto,
              onChanged: (v) => setState(() => _auto = v),
            ),
            const Text(
              'Explicit rhythm groups',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            for (final t in _tuplets)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${t.actualCount}:${t.normalCount} · 1/${3840 ~/ t.baseDuration} · quarter-note beat ${1 + t.start.approximateTicks / 960}',
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove triplet interpretation',
                    onPressed: () => setState(() => _tuplets.remove(t)),
                    icon: const Icon(Icons.close, size: 16),
                  ),
                ],
              ),
            Row(
              children: [
                Expanded(
                  child: DropdownButton<int>(
                    isExpanded: true,
                    value: _base,
                    items: [
                      for (final base in [960, 480, 240])
                        DropdownMenuItem(
                          value: base,
                          child: Text('1/${3840 ~/ base} triplet'),
                        ),
                    ],
                    onChanged: (v) => setState(() {
                      _base = v!;
                      _start = 0;
                    }),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButton<int>(
                    isExpanded: true,
                    value: starts.contains(_start) ? _start : null,
                    hint: const Text('No room'),
                    items: [
                      for (final t in starts)
                        DropdownMenuItem(
                          value: t,
                          child: Text('Beat ${1 + t / 960}'),
                        ),
                    ],
                    onChanged: (v) => setState(() => _start = v!),
                  ),
                ),
                IconButton(
                  tooltip: 'Add explicit triplet',
                  onPressed: starts.isEmpty
                      ? null
                      : () => setState(() {
                          _tuplets.add(
                            TupletHint(
                              start: MusicalPosition.fromTicks(_start),
                              baseDuration: _base,
                            ),
                          );
                        }),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            const Text(
              'Beat numbers above count quarter notes. Explicit groups resolve ambiguous rhythms; removing a group restores automatic interpretation.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
      actions: [
        AppButton(
          label: 'Reset',
          variant: AppButtonVariant.ghost,
          onPressed: () => setState(() {
            _groups.clear();
            _auto = true;
            _tuplets = [];
            _error = null;
          }),
        ),
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          label: 'Apply',
          variant: AppButtonVariant.primary,
          onPressed: _save,
        ),
      ],
    );
  }
}
