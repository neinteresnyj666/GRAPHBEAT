import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/instrument.dart';
import '../../domain/entities/staff_voicing.dart';
import '../../../../core/widgets/app_dropdown.dart';
import '../controllers/editor_controller.dart';
import '../../../playback/presentation/playback_controller.dart';

/// Компактные команды тактов, видимых строк и выбранной ноты.
/// Горизонтальный scroll сохраняет доступность действий на узком экране.
class EditorTools extends ConsumerWidget {
  const EditorTools({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorControllerProvider);
    final c = ref.read(editorControllerProvider.notifier);
    final play = ref.watch(playbackProvider);
    final audio = ref.read(playbackProvider.notifier);
    return SizedBox(
      height: 42,
      child: Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              AppDropdown<StaffVoicing>(
                value: state.voicing,
                tooltip: 'Score voicing',
                eyebrow: 'VOICING',
                minWidth: 190,
                items: [
                  for (final mode in StaffVoicing.values)
                    AppDropdownItem(
                      value: mode,
                      label: mode.label,
                    ),
                ],
                onSelected: c.setVoicing,
              ),
              const SizedBox(width: 12),
              PopupMenuButton<String>(
                tooltip: 'Measure actions',
                onSelected: (v) {
                  switch (v) {
                    case 'duplicate':
                      c.duplicateMeasure();
                    case 'delete':
                      c.deleteMeasure();
                    case 'left':
                      c.reorderMeasure(-1);
                    case 'right':
                      c.reorderMeasure(1);
                  }
                },
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Icon(Icons.view_week_outlined, size: 16),
                      SizedBox(width: 6),
                      Text('Measure'),
                      Icon(Icons.arrow_drop_down, size: 16),
                    ],
                  ),
                ),
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'duplicate',
                    child: Text('Duplicate measure'),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    enabled: state.pattern.measureCount > 1,
                    child: const Text('Delete measure (undoable)'),
                  ),
                  PopupMenuItem(
                    value: 'left',
                    enabled: state.selectedMeasureIndex > 0,
                    child: const Text('Move earlier'),
                  ),
                  PopupMenuItem(
                    value: 'right',
                    enabled:
                        state.selectedMeasureIndex <
                        state.pattern.measureCount - 1,
                    child: const Text('Move later'),
                  ),
                ],
              ),
              PopupMenuButton<String>(
                tooltip: 'Visible instrument rows',
                onSelected: c.toggleInstrument,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Icon(Icons.tune, size: 16),
                      SizedBox(width: 6),
                      Text('Kit'),
                      Icon(Icons.arrow_drop_down, size: 16),
                    ],
                  ),
                ),
                itemBuilder: (_) => [
                  for (final i in DrumKit.all)
                    CheckedPopupMenuItem(
                      value: i.id,
                      checked: state.visibleInstrumentIds.contains(i.id),
                      child: Text(i.name),
                    ),
                ],
              ),
              IconButton(
                tooltip: 'Metronome',
                isSelected: play.click,
                onPressed: audio.toggleClick,
                icon: const Icon(Icons.timer_outlined, size: 19),
              ),
              IconButton(
                tooltip: 'Loop playback',
                isSelected: play.loop,
                onPressed: audio.toggleLoop,
                icon: const Icon(Icons.repeat, size: 19),
              ),
              if (state.selectedNote != null) ...[
                IconButton(
                  tooltip: 'Move note left',
                  onPressed: () => c.moveSelectedNote(-1),
                  icon: const Icon(Icons.chevron_left, size: 20),
                ),
                IconButton(
                  tooltip: 'Move note right',
                  onPressed: () => c.moveSelectedNote(1),
                  icon: const Icon(Icons.chevron_right, size: 20),
                ),
                PopupMenuButton<int>(
                  tooltip: 'Note duration',
                  onSelected: c.setDuration,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      'Duration: ${state.selectedNote!.durationTicks} ticks',
                    ),
                  ),
                  itemBuilder: (_) => [
                    for (final v in [
                      (1920, 'Half'),
                      (1440, 'Dotted quarter'),
                      (960, 'Quarter'),
                      (720, 'Dotted eighth'),
                      (480, 'Eighth'),
                      (320, 'Eighth triplet'),
                      (240, 'Sixteenth'),
                      (160, 'Sixteenth triplet'),
                      (120, '32nd'),
                      (80, '32nd triplet'),
                    ])
                      PopupMenuItem(
                        value: v.$1,
                        enabled:
                            state.selectedNote!.tick + v.$1 <=
                            state.selectionMeasure!.lengthTicks,
                        child: Text(v.$2),
                      ),
                  ],
                ),
              ],
              if (play.error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    play.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
