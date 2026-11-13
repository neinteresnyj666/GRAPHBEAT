import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utilities/platform_shortcuts.dart';
import '../../../../core/widgets/app_context_menu.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/tuplet_group.dart';
import 'studio_menu.dart';

enum NoteMenuAction {
  normal,
  accent,
  ghost,
  open,
  clearTechnique,
  sideStick,
  rimshot,
  deadStroke,
  halfOpen,
  choked,
  singleRoll,
  doubleRoll,
  tripleRoll,
  buzzRoll,
  configureRoll,
  clearRoll,
  flam,
  drag,
  ruff,
  clearGraceGroup,
  stickingRight,
  stickingLeft,
  clearSticking,
  editTuplet,
  removeTuplet,
  teacherComment,
  delete,
}

/// Shows the hit action menu. Callers are responsible for selecting the note
/// before invoking this so the menu and the inspector agree on the target.
Future<NoteMenuAction?> showNoteContextMenu({
  required BuildContext context,
  required Offset globalPosition,
  required DrumNote note,
  required DrumInstrument instrument,
  bool hasTeacherComment = false,
  bool createGraceFromSelection = false,
  bool hasRoll = false,
  TupletGroup? tupletGroup,
}) {
  final StudioPalette palette = Theme.of(context).extension<StudioPalette>()!;
  final bool supportsRoll =
      instrument.family == InstrumentFamily.snare ||
      instrument.family == InstrumentFamily.tom;
  final List<AppMenuItem<NoteMenuAction>> items = <AppMenuItem<NoteMenuAction>>[
    AppMenuItem<NoteMenuAction>(
      label: 'Articulation',
      icon: _iconFor(note.articulation),
      children: <AppMenuItem<NoteMenuAction>>[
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
      ],
    ),
    if (instrument.supportedTechniques.length > 1)
      AppMenuItem<NoteMenuAction>(
        label: 'Technique',
        icon: _iconForTechnique(note.technique),
        children: <AppMenuItem<NoteMenuAction>>[
          if (note.technique != DrumTechnique.standard)
            const AppMenuItem<NoteMenuAction>(
              value: NoteMenuAction.clearTechnique,
              label: 'Standard',
              icon: Icons.restart_alt_rounded,
            ),
          for (final DrumTechnique technique in instrument.supportedTechniques)
            AppMenuItem<NoteMenuAction>(
              value: _menuActionForTechnique(technique),
              label: technique.label,
              icon: _iconForTechnique(technique),
              checked: note.technique == technique,
            ),
        ],
      ),
    if (supportsRoll)
      AppMenuItem<NoteMenuAction>(
        label: 'Roll',
        icon: Icons.multiline_chart_rounded,
        children: <AppMenuItem<NoteMenuAction>>[
          AppMenuItem<NoteMenuAction>(
            value: NoteMenuAction.singleRoll,
            label: 'Single-stroke',
            icon: Icons.multiline_chart_rounded,
            checked: note.roll?.kind == RollKind.singleStroke,
          ),
          AppMenuItem<NoteMenuAction>(
            value: NoteMenuAction.doubleRoll,
            label: 'Double-stroke',
            icon: Icons.multiline_chart_rounded,
            checked: note.roll?.kind == RollKind.doubleStroke,
          ),
          AppMenuItem<NoteMenuAction>(
            value: NoteMenuAction.tripleRoll,
            label: 'Triple-stroke',
            icon: Icons.multiline_chart_rounded,
            checked: note.roll?.kind == RollKind.tripleStroke,
          ),
          AppMenuItem<NoteMenuAction>(
            value: NoteMenuAction.buzzRoll,
            label: 'Buzz roll',
            icon: Icons.waves_rounded,
            checked: note.roll?.kind == RollKind.buzz,
          ),
          const AppMenuItem<NoteMenuAction>(
            value: NoteMenuAction.configureRoll,
            label: 'Roll settings…',
            icon: Icons.tune_rounded,
          ),
          if (hasRoll)
            const AppMenuItem<NoteMenuAction>(
              value: NoteMenuAction.clearRoll,
              label: 'Remove roll',
              icon: Icons.remove_circle_outline_rounded,
            ),
        ],
      ),
    AppMenuItem<NoteMenuAction>(
      label: 'Grace notes',
      icon: note.graceGroup == null
          ? Icons.more_horiz_rounded
          : Icons.link_rounded,
      children: note.graceGroup == null
          ? <AppMenuItem<NoteMenuAction>>[
              AppMenuItem<NoteMenuAction>(
                value: NoteMenuAction.flam,
                label: createGraceFromSelection ? 'Create flam' : 'Add flam',
                icon: Icons.more_horiz_rounded,
              ),
              AppMenuItem<NoteMenuAction>(
                value: NoteMenuAction.drag,
                label: createGraceFromSelection ? 'Create drag' : 'Add drag',
                icon: Icons.drag_handle_rounded,
              ),
              AppMenuItem<NoteMenuAction>(
                value: NoteMenuAction.ruff,
                label: createGraceFromSelection ? 'Create ruff' : 'Add ruff',
                icon: Icons.queue_music_rounded,
              ),
            ]
          : const <AppMenuItem<NoteMenuAction>>[
              AppMenuItem<NoteMenuAction>(
                value: NoteMenuAction.clearGraceGroup,
                label: 'Remove grace group',
                icon: Icons.link_off_rounded,
              ),
            ],
    ),
    AppMenuItem<NoteMenuAction>(
      label: 'Sticking',
      icon: note.sticking == StickingHand.left
          ? Icons.back_hand_outlined
          : Icons.front_hand_outlined,
      children: <AppMenuItem<NoteMenuAction>>[
        AppMenuItem<NoteMenuAction>(
          value: NoteMenuAction.stickingRight,
          label: 'Right hand (R)',
          icon: Icons.front_hand_outlined,
          checked: note.sticking == StickingHand.right,
        ),
        AppMenuItem<NoteMenuAction>(
          value: NoteMenuAction.stickingLeft,
          label: 'Left hand (L)',
          icon: Icons.back_hand_outlined,
          checked: note.sticking == StickingHand.left,
        ),
        if (note.sticking != null)
          const AppMenuItem<NoteMenuAction>(
            value: NoteMenuAction.clearSticking,
            label: 'Clear sticking',
            icon: Icons.remove_circle_outline_rounded,
          ),
      ],
    ),
    if (tupletGroup != null)
      AppMenuItem<NoteMenuAction>(
        label: 'Tuplet · ${tupletGroup.actualCount}:${tupletGroup.normalCount}',
        icon: Icons.more_time_rounded,
        children: const <AppMenuItem<NoteMenuAction>>[
          AppMenuItem<NoteMenuAction>(
            value: NoteMenuAction.editTuplet,
            label: 'Edit group…',
            icon: Icons.tune_rounded,
          ),
          AppMenuItem<NoteMenuAction>(
            value: NoteMenuAction.removeTuplet,
            label: 'Remove grouping',
            icon: Icons.link_off_rounded,
          ),
        ],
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
    skin: AppContextMenuSkin(
      menu: studioMenuStyle(palette, alignment: AlignmentDirectional.topStart),
      item: studioMenuButtonStyle(palette),
    ),
  );
}

NoteMenuAction _menuActionForTechnique(DrumTechnique technique) =>
    switch (technique) {
      DrumTechnique.standard => NoteMenuAction.clearTechnique,
      DrumTechnique.sideStick => NoteMenuAction.sideStick,
      DrumTechnique.rimshot => NoteMenuAction.rimshot,
      DrumTechnique.deadStroke => NoteMenuAction.deadStroke,
      DrumTechnique.halfOpen => NoteMenuAction.halfOpen,
      DrumTechnique.choked => NoteMenuAction.choked,
    };

IconData _iconForTechnique(DrumTechnique technique) => switch (technique) {
  DrumTechnique.standard => Icons.circle_outlined,
  DrumTechnique.sideStick => Icons.horizontal_rule_rounded,
  DrumTechnique.rimshot => Icons.filter_center_focus_rounded,
  DrumTechnique.deadStroke => Icons.circle_rounded,
  DrumTechnique.halfOpen => Icons.radio_button_checked_rounded,
  DrumTechnique.choked => Icons.stop_circle_outlined,
};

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
