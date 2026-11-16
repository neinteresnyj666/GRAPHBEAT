import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../domain/entities/measure.dart';
import '../../domain/entities/pattern.dart';
import '../../domain/entities/time_signature.dart';
import '../controllers/editor_controller.dart';
import '../controllers/editor_state.dart';

class EditorStructureBar extends ConsumerWidget {
  const EditorStructureBar({super.key, required this.onNavigate});

  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EditorState state = ref.watch(editorControllerProvider);
    final StudioPalette palette = context.studio;
    final DrumPattern pattern = state.pattern;
    final String? activeSectionId = pattern.sections
        .where(
          (MeasureSection section) =>
              state.selectedMeasureIndex >= section.startIndex &&
              state.selectedMeasureIndex < section.endIndex,
        )
        .firstOrNull
        ?.firstMeasureId;
    return Container(
      width: double.infinity,
      margin: EdgeInsets.symmetric(horizontal: context.isCompact ? 10 : 22),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: <Widget>[
          Text('STRUCTURE', style: StudioTypography.overline(palette)),
          const SizedBox(width: 10),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  for (final MeasureSection section in pattern.sections)
                    Padding(
                      padding: const EdgeInsets.only(right: 5),
                      child: _SectionChip(
                        section: section,
                        active: section.firstMeasureId == activeSectionId,
                        palette: palette,
                        onPressed: () => onNavigate(section.firstMeasureId),
                      ),
                    ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Add section',
            onPressed: () => _createSection(context, ref),
            icon: const Icon(Icons.add_rounded, size: 18),
            visualDensity: VisualDensity.compact,
          ),
          const SizedBox(width: 4),
          AppButton(
            label: 'Structure',
            onPressed: () => showEditorStructureDialog(context, ref),
            size: AppButtonSize.compact,
            variant: AppButtonVariant.secondary,
          ),
        ],
      ),
    );
  }

  Future<void> _createSection(BuildContext context, WidgetRef ref) async {
    final EditorState state = ref.read(editorControllerProvider);
    final String? name = await _askSectionName(context);
    if (name == null || !context.mounted) return;
    final Measure selected = state.selectedMeasure;
    ref
        .read(editorControllerProvider.notifier)
        .createSectionAfter(
          afterMeasureId: selected.id,
          name: name,
          measureCount: 4,
          timeSignature: selected.timeSignature,
        );
  }
}

class _SectionChip extends StatefulWidget {
  const _SectionChip({
    required this.section,
    required this.active,
    required this.palette,
    required this.onPressed,
  });
  final MeasureSection section;
  final bool active;
  final StudioPalette palette;
  final VoidCallback onPressed;

  @override
  State<_SectionChip> createState() => _SectionChipState();
}

class _SectionChipState extends State<_SectionChip> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => hovered = true),
    onExit: (_) => setState(() => hovered = false),
    child: InkWell(
      onTap: widget.onPressed,
      borderRadius: BorderRadius.circular(6),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: widget.active || hovered
              ? widget.palette.surfaceInteractive
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: widget.active
                ? widget.palette.borderStrong
                : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              widget.section.displayName,
              style: StudioTypography.figure(widget.palette, size: 11),
            ),
            const SizedBox(width: 7),
            Text(
              '${widget.section.measureCount} bars',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
      ),
    ),
  );
}

Future<String?> _askSectionName(
  BuildContext context, {
  String initial = '',
}) async {
  final TextEditingController controller = TextEditingController(text: initial);
  final String? result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(initial.isEmpty ? 'Add section' : 'Rename section'),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLength: 32,
        decoration: const InputDecoration(labelText: 'Section name'),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text.trim()),
          child: Text(initial.isEmpty ? 'Add' : 'Save'),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}

Future<void> showEditorStructureDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  await showDialog<void>(
    context: context,
    builder: (_) => const _StructureDialog(),
  );
}

class _StructureDialog extends ConsumerStatefulWidget {
  const _StructureDialog();
  @override
  ConsumerState<_StructureDialog> createState() => _StructureDialogState();
}

class _StructureDialogState extends ConsumerState<_StructureDialog> {
  int measuresPerSquare = 4;

  @override
  Widget build(BuildContext context) {
    final EditorState state = ref.watch(editorControllerProvider);
    final EditorController editor = ref.read(editorControllerProvider.notifier);
    final StudioPalette palette = context.studio;
    return AlertDialog(
      title: const Text('Project structure'),
      content: SizedBox(
        width: 500,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Expanded(child: Text('Measures per square')),
                DropdownButton<int>(
                  value: measuresPerSquare,
                  items: const <DropdownMenuItem<int>>[
                    DropdownMenuItem(value: 2, child: Text('2 bars')),
                    DropdownMenuItem(value: 4, child: Text('4 bars')),
                    DropdownMenuItem(value: 8, child: Text('8 bars')),
                  ],
                  onChanged: (value) =>
                      setState(() => measuresPerSquare = value ?? 4),
                ),
              ],
            ),
            const Divider(),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: <Widget>[
                  for (var i = 0; i < state.pattern.sections.length; i++)
                    _SectionEditorRow(
                      section: state.pattern.sections[i],
                      index: i,
                      count: state.pattern.sections.length,
                      palette: palette,
                      measuresPerSquare: measuresPerSquare,
                      onRename: (id, name) => editor.renameSection(id, name),
                      onCount: (id, count) =>
                          editor.setSectionMeasureCount(id, count),
                      onMove: (id, index) => editor.moveSection(id, index),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _addSection(context, state, editor),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add section'),
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }

  Future<void> _addSection(
    BuildContext context,
    EditorState state,
    EditorController editor,
  ) async {
    final String? name = await _askSectionName(context);
    if (name == null || !context.mounted || name.isEmpty) return;
    final TimeSignature? meter = await showDialog<TimeSignature>(
      context: context,
      builder: (context) =>
          _NewSectionMeterDialog(initial: state.selectedMeasure.timeSignature),
    );
    if (meter == null || !context.mounted) return;
    final MeasureSection active = state.pattern.sections.firstWhere(
      (section) =>
          state.selectedMeasureIndex >= section.startIndex &&
          state.selectedMeasureIndex < section.endIndex,
    );
    editor.createSectionAfter(
      afterMeasureId: state.pattern.measures[active.endIndex - 1].id,
      name: name,
      measureCount: measuresPerSquare,
      timeSignature: meter,
    );
  }
}

class _NewSectionMeterDialog extends StatelessWidget {
  const _NewSectionMeterDialog({required this.initial});
  final TimeSignature initial;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('New measure size'),
    content: DropdownButtonFormField<TimeSignature>(
      initialValue: initial,
      items: <DropdownMenuItem<TimeSignature>>[
        for (final TimeSignature meter in TimeSignature.presets)
          DropdownMenuItem(value: meter, child: Text(meter.label)),
      ],
      onChanged: (meter) {
        if (meter != null) Navigator.pop(context, meter);
      },
    ),
  );
}

class _SectionEditorRow extends StatelessWidget {
  const _SectionEditorRow({
    required this.section,
    required this.index,
    required this.count,
    required this.palette,
    required this.measuresPerSquare,
    required this.onRename,
    required this.onCount,
    required this.onMove,
  });
  final MeasureSection section;
  final int index;
  final int count;
  final StudioPalette palette;
  final int measuresPerSquare;
  final void Function(String, String) onRename;
  final void Function(String, int) onCount;
  final void Function(String, int) onMove;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: <Widget>[
        Expanded(
          child: Text(
            section.displayName,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        IconButton(
          tooltip: 'Rename',
          onPressed: () async {
            final String? name = await _askSectionName(
              context,
              initial: section.name ?? '',
            );
            if (name != null && name.isNotEmpty) {
              onRename(section.firstMeasureId, name);
            }
          },
          icon: const Icon(Icons.edit_outlined, size: 17),
        ),
        IconButton(
          tooltip: 'Move up',
          onPressed: index > 0
              ? () => onMove(section.firstMeasureId, index - 1)
              : null,
          icon: const Icon(Icons.keyboard_arrow_up_rounded),
        ),
        IconButton(
          tooltip: 'Move down',
          onPressed: index + 1 < count
              ? () => onMove(section.firstMeasureId, index + 1)
              : null,
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
        ),
        IconButton(
          tooltip: 'Transfer one measure out',
          onPressed: section.measureCount > 1 && count > 1
              ? () => onCount(section.firstMeasureId, section.measureCount - 1)
              : null,
          icon: const Icon(Icons.remove_rounded),
        ),
        SizedBox(
          width: 70,
          child: Text(
            '${section.measureCount} bars · ${(section.measureCount / measuresPerSquare).toStringAsFixed(section.measureCount % measuresPerSquare == 0 ? 0 : 1)} squares',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: palette.textSecondary),
          ),
        ),
        IconButton(
          tooltip: 'Transfer one measure in',
          onPressed: count > 1
              ? () => onCount(section.firstMeasureId, section.measureCount + 1)
              : null,
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    ),
  );
}
