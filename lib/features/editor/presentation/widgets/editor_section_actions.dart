import 'package:flutter/material.dart';

import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../domain/entities/pattern.dart';
import '../controllers/editor_controller.dart';
import 'section_name_autocomplete_field.dart';

// Shared section actions for the Sheet bar and Sequencer navigator.
Future<void> renameStructureSection(
  BuildContext context,
  EditorController editor,
  MeasureSection section,
) async {
  final String? name = await showDialog<String>(
    context: context,
    builder: (_) => SectionNameDialog(initialName: section.name ?? ''),
  );
  if (name != null) {
    editor.renameSection(section.firstMeasureId, name.trim());
  }
}

void clearStructureSectionName(
  EditorController editor,
  MeasureSection section,
) {
  editor.renameSection(section.firstMeasureId, '');
}

class SectionNameDialog extends StatefulWidget {
  const SectionNameDialog({
    super.key,
    required this.initialName,
    this.rangeDescription,
  });

  final String initialName;
  final String? rangeDescription;

  @override
  State<SectionNameDialog> createState() => _SectionNameDialogState();
}

class _SectionNameDialogState extends State<SectionNameDialog> {
  late final TextEditingController input = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    eyebrow: 'Structure',
    title: widget.rangeDescription == null
        ? 'Rename section'
        : 'Create section from selection',
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.rangeDescription case final description?) ...[
          Text(description),
          const SizedBox(height: 14),
        ],
        SectionNameAutocompleteField(
          controller: input,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Section name'),
          onFieldSubmitted: (value) => Navigator.of(context).pop(value),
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
        label: widget.rangeDescription == null ? 'Save' : 'Create section',
        variant: AppButtonVariant.primary,
        onPressed: () => Navigator.of(context).pop(input.text),
      ),
    ],
  );
}

Future<void> deleteStructureSection(
  BuildContext context,
  EditorController editor,
  DrumPattern pattern,
  MeasureSection section,
) async {
  if (pattern.measureCount <= section.measureCount) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(
        content: Text('A project must contain at least one measure.'),
      ),
    );
    return;
  }
  final Set<String> ids = pattern.measures
      .skip(section.startIndex)
      .take(section.measureCount)
      .map((measure) => measure.id)
      .toSet();
  final bool hasNotes =
      pattern.measures
          .skip(section.startIndex)
          .take(section.measureCount)
          .any((measure) => measure.notes.isNotEmpty) ||
      pattern.variations.any(
        (variation) => variation.notesByMeasureId.entries.any(
          (entry) => ids.contains(entry.key) && entry.value.isNotEmpty,
        ),
      );
  if (hasNotes) {
    final bool confirmed = await showAppConfirmation(
      context: context,
      title: 'Delete ${section.displayName}?',
      description:
          'This removes ${section.measureCount} ${section.measureCount == 1 ? 'measure' : 'measures'} and their notes from the project. You can undo this action.',
      confirmLabel: 'Delete section',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
  }
  editor.deleteSection(section.firstMeasureId);
}
