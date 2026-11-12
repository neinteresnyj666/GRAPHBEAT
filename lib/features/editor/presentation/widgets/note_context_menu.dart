import 'package:flutter/material.dart';

import '../../../../core/utilities/platform_shortcuts.dart';
import '../../../../core/widgets/app_context_menu.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/note.dart';

enum NoteMenuAction { normal, accent, ghost, open, teacherComment, delete }

/// Shows the hit action menu. Callers are responsible for selecting the note
/// before invoking this so the menu and the inspector agree on the target.
Future<NoteMenuAction?> showNoteContextMenu({
  required BuildContext context,
  required Offset globalPosition,
  required DrumNote note,
  required DrumInstrument instrument,
  bool hasTeacherComment = false,
}) {
  final List<AppMenuItem<NoteMenuAction>> items = <AppMenuItem<NoteMenuAction>>[
    for (final NoteArticulation articulation
        in instrument.supportedArticulations)
      AppMenuItem<NoteMenuAction>(
        value: _menuActionFor(articulation),
        label: articulation == NoteArticulation.normal
            ? 'Normal hit'
            : articulation.label,
        icon: _iconFor(articulation),
        checked: note.articulation == articulation,
      ),
    AppMenuItem<NoteMenuAction>(
      value: NoteMenuAction.teacherComment,
      label: hasTeacherComment ? 'Edit teacher note' : 'Add teacher note',
      icon: Icons.sticky_note_2_outlined,
      checked: hasTeacherComment,
    ),
    AppMenuItem<NoteMenuAction>(
      value: NoteMenuAction.delete,
      label: 'Delete hit',
      icon: Icons.delete_outline_rounded,
      destructive: true,
      shortcut: PlatformShortcuts.delete,
    ),
  ];

  return showAppContextMenu<NoteMenuAction>(
    context: context,
    globalPosition: globalPosition,
    items: items,
  );
}

NoteMenuAction _menuActionFor(NoteArticulation articulation) {
  return switch (articulation) {
    NoteArticulation.normal => NoteMenuAction.normal,
    NoteArticulation.accent => NoteMenuAction.accent,
    NoteArticulation.ghost => NoteMenuAction.ghost,
    NoteArticulation.open => NoteMenuAction.open,
  };
}

IconData _iconFor(NoteArticulation articulation) {
  return switch (articulation) {
    NoteArticulation.normal => Icons.circle_outlined,
    NoteArticulation.accent => Icons.chevron_right_rounded,
    NoteArticulation.ghost => Icons.blur_on_rounded,
    NoteArticulation.open => Icons.radio_button_checked_rounded,
  };
}
