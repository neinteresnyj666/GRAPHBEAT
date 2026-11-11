import 'package:flutter/material.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_dialog.dart';

/// What to do with an edited project name: reuse it here or start a new chart.
enum ProjectNameAction { rename, createNew }

/// Shown only when the typed name differs from the current one.
Future<ProjectNameAction?> showProjectNameDialog({
  required BuildContext context,
  required String currentName,
  required String nextName,
}) {
  return showDialog<ProjectNameAction>(
    context: context,
    barrierColor: Theme.of(context).colorScheme.scrim,
    builder: (BuildContext context) =>
        _ProjectNameDialog(currentName: currentName, nextName: nextName),
  );
}

class _ProjectNameDialog extends StatelessWidget {
  const _ProjectNameDialog({required this.currentName, required this.nextName});

  final String currentName;
  final String nextName;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return AppDialog(
      eyebrow: 'Project name',
      title: 'Apply the new name',
      description:
          '“$nextName” differs from “$currentName”. Rename this project or '
          'start a new one with this name.',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton.icon(
              onPressed: () =>
                  Navigator.of(context).pop(ProjectNameAction.rename),
              icon: const Icon(
                Icons.drive_file_rename_outline_rounded,
                size: 18,
              ),
              label: const Text('Rename this project'),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton.icon(
              onPressed: () =>
                  Navigator.of(context).pop(ProjectNameAction.createNew),
              icon: const Icon(Icons.note_add_outlined, size: 18),
              label: const Text('Create new project'),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'A new project opens in its own tab; this one stays as it is.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      actions: <Widget>[
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
