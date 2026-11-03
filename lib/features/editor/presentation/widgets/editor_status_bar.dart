import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../projects/presentation/project_actions.dart';
import '../controllers/editor_controller.dart';

class EditorStatusBar extends ConsumerWidget {
  const EditorStatusBar({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pattern = ref.watch(editorControllerProvider).pattern;
    final saved = ref.watch(savedPatternProvider) == pattern;
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      decoration: BoxDecoration(color: Colors.transparent),
      child: Row(
        children: [
          Icon(
            saved ? Icons.check_circle_outline : Icons.circle_outlined,
            size: 12,
            color: saved
                ? context.studio.success
                : context.studio.textSecondary,
          ),
          const SizedBox(width: 8),
          Text(
            saved ? 'SAVED LOCALLY' : 'UNSAVED CHANGES',
            style: const TextStyle(fontSize: 10),
          ),
          const Spacer(),
          const Text('960 PPQ', style: TextStyle(fontSize: 10)),
        ],
      ),
    );
  }
}
