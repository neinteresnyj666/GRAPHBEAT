import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utilities/platform_shortcuts.dart';
import '../../../../core/widgets/app_context_menu.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/note.dart';
import 'studio_menu.dart';

enum NoteMenuAction {
  normal,
  accent,
  ghost,
  open,
  footSplash,
  clearTechnique,
  sideStick,
  rimshot,
  halfOpen,
  techniqueOpen,
  pedal,
  bell,
  edge,
  choked,
  doubleRoll,
  clearRoll,
  flam,
  clearGraceGroup,
  assignSticking,
  stickingRight,
  stickingLeft,
  clearSticking,
  delete,
}

/// Shows the hit action menu. Callers are responsible for selecting the note
/// before invoking this so the menu and the inspector agree on the target.
Future<NoteMenuAction?> showNoteContextMenu({
  required BuildContext context,
  required Offset globalPosition,
  required DrumNote note,
  required DrumInstrument instrument,
  bool hasRoll = false,
}) {
  final StudioPalette palette = Theme.of(context).extension<StudioPalette>()!;
  final List<AppMenuItem<NoteMenuAction>> items = <AppMenuItem<NoteMenuAction>>[
    AppMenuItem<NoteMenuAction>(
      label: 'Articulation',
      icon: _iconFor(note.articulation),
      children: <AppMenuItem<NoteMenuAction>>[
        for (final NoteArticulation articulation
            in instrument.supportedArticulations)
          AppMenuItem<NoteMenuAction>(
            value:
                note.articulation == articulation &&
                    articulation != NoteArticulation.normal
                ? NoteMenuAction.normal
                : _menuActionFor(articulation),
            label: articulation == NoteArticulation.normal
                ? 'Normal hit'
                : articulation.label,
            icon: _iconFor(articulation),
            checked: note.articulation == articulation,
          ),
      ],
    ),
    if (instrument.supportedTechniques.length > 1 ||
        instrument.supportsGraceTechnique)
      AppMenuItem<NoteMenuAction>(
        label: 'Technique',
        icon: _iconForTechnique(note.technique),
        children: <AppMenuItem<NoteMenuAction>>[
          for (final DrumTechnique technique in instrument.supportedTechniques)
            AppMenuItem<NoteMenuAction>(
              value:
                  note.technique == technique &&
                      technique != DrumTechnique.standard
                  ? NoteMenuAction.clearTechnique
                  : _menuActionForTechnique(technique),
              label: technique.label,
              icon: _iconForTechnique(technique),
              checked: note.technique == technique,
            ),
          if (instrument.supportsGraceTechnique)
            AppMenuItem<NoteMenuAction>(
              value: note.graceGroup == null
                  ? NoteMenuAction.flam
                  : NoteMenuAction.clearGraceGroup,
              label: 'Flam grace note',
              icon: Icons.music_note_rounded,
              checked: note.graceGroup != null,
            ),
        ],
      ),
    const AppMenuItem<NoteMenuAction>(
      value: NoteMenuAction.assignSticking,
      label: 'Sticking',
      icon: Icons.front_hand_outlined,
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
      DrumTechnique.halfOpen => NoteMenuAction.halfOpen,
      DrumTechnique.open => NoteMenuAction.techniqueOpen,
      DrumTechnique.pedal => NoteMenuAction.pedal,
      DrumTechnique.bell => NoteMenuAction.bell,
      DrumTechnique.edge => NoteMenuAction.edge,
      DrumTechnique.choked => NoteMenuAction.choked,
    };

IconData _iconForTechnique(DrumTechnique technique) => switch (technique) {
  DrumTechnique.standard => Icons.circle_outlined,
  DrumTechnique.sideStick => Icons.horizontal_rule_rounded,
  DrumTechnique.rimshot => Icons.filter_center_focus_rounded,
  DrumTechnique.halfOpen => Icons.radio_button_checked_rounded,
  DrumTechnique.open => Icons.radio_button_unchecked_rounded,
  DrumTechnique.pedal => Icons.vertical_align_bottom_rounded,
  DrumTechnique.bell => Icons.diamond_outlined,
  DrumTechnique.edge => Icons.show_chart_rounded,
  DrumTechnique.choked => Icons.stop_circle_outlined,
};

NoteMenuAction _menuActionFor(NoteArticulation articulation) {
  return switch (articulation) {
    NoteArticulation.normal => NoteMenuAction.normal,
    NoteArticulation.accent => NoteMenuAction.accent,
    NoteArticulation.ghost => NoteMenuAction.ghost,
    NoteArticulation.open => NoteMenuAction.open,
    NoteArticulation.footSplash => NoteMenuAction.footSplash,
  };
}

IconData _iconFor(NoteArticulation articulation) {
  return switch (articulation) {
    NoteArticulation.normal => Icons.circle_outlined,
    NoteArticulation.accent => Icons.chevron_right_rounded,
    NoteArticulation.ghost => Icons.blur_on_rounded,
    NoteArticulation.open => Icons.radio_button_checked_rounded,
    NoteArticulation.footSplash => Icons.water_drop_outlined,
  };
}
