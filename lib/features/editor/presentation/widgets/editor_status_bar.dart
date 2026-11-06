import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../projects/presentation/project_actions.dart';
import '../controllers/editor_controller.dart';

class EditorStatusBar extends ConsumerWidget {
  const EditorStatusBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pattern = ref.watch(editorControllerProvider).pattern;
    final saved = ref.watch(savedPatternProvider) == pattern;
    final palette = context.studio;

    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      decoration: const BoxDecoration(color: Colors.transparent),
      child: Row(
        children: [
          SizedBox(
            width: 12,
            height: 12,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOut,
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: saved ? palette.textPrimary : Colors.transparent,
                  shape: BoxShape.circle,
                  border: saved
                      ? null
                      : Border.all(color: palette.textSecondary, width: 1),
                  boxShadow: saved
                      ? <BoxShadow>[
                          BoxShadow(
                            color: palette.textPrimary.withValues(alpha: .38),
                            blurRadius: 6,
                          ),
                          BoxShadow(
                            color: palette.textPrimary.withValues(alpha: .28),
                            blurRadius: 3,
                          ),
                        ]
                      : const <BoxShadow>[],
                ),
              ),
            ),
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
