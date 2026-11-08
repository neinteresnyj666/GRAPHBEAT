import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../controllers/editor_controller.dart';

/// Компактные команды тактов, видимых строк и выбранной ноты.
/// Горизонтальный scroll сохраняет доступность действий на узком экране.
class EditorTools extends ConsumerWidget {
  const EditorTools({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorControllerProvider);
    final c = ref.read(editorControllerProvider.notifier);
    return SizedBox(
      height: 42,
      child: Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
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
                IconButton(
                  tooltip: 'Move note up to previous instrument',
                  onPressed: () => c.moveSelectedNoteRow(-1),
                  icon: const Icon(Icons.keyboard_arrow_up, size: 20),
                ),
                IconButton(
                  tooltip: 'Move note down to next instrument',
                  onPressed: () => c.moveSelectedNoteRow(1),
                  icon: const Icon(Icons.keyboard_arrow_down, size: 20),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
