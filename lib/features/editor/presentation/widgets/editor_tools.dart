import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
