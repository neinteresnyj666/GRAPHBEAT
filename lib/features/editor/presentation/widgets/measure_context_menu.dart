import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/widgets/app_context_menu.dart';
import '../../domain/entities/instrument.dart';
import 'studio_menu.dart';

enum MeasureMenuAction { addInstrument }

enum SheetMeasureActionType {
  notation,
  sticking,
  addAfter,
  delete,
  setSection,
  duplicateSection,
  clearSection,
}

class SheetMeasureAction {
  const SheetMeasureAction(this.type, {this.sectionName});

  final SheetMeasureActionType type;
  final String? sectionName;

  static const sticking = SheetMeasureAction(SheetMeasureActionType.sticking);
  static const notation = SheetMeasureAction(SheetMeasureActionType.notation);
  static const addAfter = SheetMeasureAction(SheetMeasureActionType.addAfter);
  static const delete = SheetMeasureAction(SheetMeasureActionType.delete);
  static const duplicateSection = SheetMeasureAction(
    SheetMeasureActionType.duplicateSection,
  );
  static const clearSection = SheetMeasureAction(
    SheetMeasureActionType.clearSection,
  );
}

Future<SheetMeasureAction?> showSheetMeasureContextMenu({
  required BuildContext context,
  required Offset globalPosition,
  required bool canDelete,
  required String? currentSection,
  int selectedMeasureCount = 1,
  bool canAssignSticking = false,
}) {
  final StudioPalette palette = Theme.of(context).extension<StudioPalette>()!;
  return showAppContextMenu<SheetMeasureAction>(
    context: context,
    globalPosition: globalPosition,
    skin: AppContextMenuSkin(
      menu: studioMenuStyle(palette, alignment: AlignmentDirectional.topStart),
      item: studioMenuButtonStyle(palette),
    ),
    items: <AppMenuItem<SheetMeasureAction>>[
      const AppMenuItem<SheetMeasureAction>(
        value: SheetMeasureAction.notation,
        label: 'Notation settings',
        icon: Icons.music_note_outlined,
      ),
      AppMenuItem<SheetMeasureAction>(
        value: SheetMeasureAction.sticking,
        label: 'Sticking',
        icon: Icons.front_hand_outlined,
        enabled: canAssignSticking,
      ),
      const AppMenuItem<SheetMeasureAction>(
        value: SheetMeasureAction.addAfter,
        label: 'Add measure after',
        icon: Icons.add_rounded,
        accent: studioMenuAccent,
      ),
      AppMenuItem<SheetMeasureAction>(
        value: SheetMeasureAction.delete,
        label: selectedMeasureCount > 1
            ? 'Delete $selectedMeasureCount measures'
            : 'Delete measure',
        icon: Icons.delete_outline_rounded,
        destructive: true,
        enabled: canDelete,
      ),
      AppMenuItem<SheetMeasureAction>(
        label: 'Section',
        icon: Icons.segment_rounded,
        children: <AppMenuItem<SheetMeasureAction>>[
          if (currentSection != null)
            const AppMenuItem<SheetMeasureAction>(
              value: SheetMeasureAction.duplicateSection,
              label: 'Duplicate section',
              icon: Icons.copy_all_rounded,
            ),
          for (final String name in const <String>[
            'Intro',
            'Verse',
            'Chorus',
            'Bridge',
            'Outro',
          ])
            AppMenuItem<SheetMeasureAction>(
              value: SheetMeasureAction(
                SheetMeasureActionType.setSection,
                sectionName: name,
              ),
              label: name,
              enabled: currentSection != name,
            ),
          if (currentSection != null)
            const AppMenuItem<SheetMeasureAction>(
              value: SheetMeasureAction.clearSection,
              label: 'Clear section',
              icon: Icons.remove_circle_outline_rounded,
            ),
        ],
      ),
    ],
  );
}

class MeasureMenuResult {
  const MeasureMenuResult(this.action, {this.instrumentId});

  final MeasureMenuAction action;
  final String? instrumentId;
}

const List<(String, List<String>)> _instrumentGroups = [
  ('Snare', ['snare']),
  ('Kick', ['kick']),
  ('Hi-Hat', ['hi-hat', 'closed-hi-hat', 'open-hi-hat', 'pedal-hi-hat']),
  ('Toms', ['high-tom', 'mid-tom', 'low-tom']),
  ('Cymbals', ['crash', 'ride', 'ride-bell', 'china', 'splash', 'stack']),
  ('Perc', ['cowbell']),
];

/// Меню пустого места сетки: открывается правой кнопкой по такту, у которого
/// нет ноты под указателем.
///
/// Оформление и анимация задаются общими токенами [studioMenuStyle] и
/// [studioMenuButtonStyle], поэтому меню выглядит и раскрывается так же, как
/// меню инструментов в левой колонке.
Future<MeasureMenuResult?> showMeasureContextMenu({
  required BuildContext context,
  required Offset globalPosition,
  required Set<String> visibleInstrumentIds,
}) {
  final StudioPalette palette = Theme.of(context).extension<StudioPalette>()!;
  return showAppContextMenu<MeasureMenuResult>(
    context: context,
    globalPosition: globalPosition,
    skin: AppContextMenuSkin(
      menu: studioMenuStyle(palette, alignment: AlignmentDirectional.topStart),
      item: studioMenuButtonStyle(palette),
    ),
    items: <AppMenuItem<MeasureMenuResult>>[
      AppMenuItem<MeasureMenuResult>(
        label: 'Add instrument',
        icon: Icons.add_circle_outline_rounded,
        children: [
          for (final (groupName, instrumentIds) in _instrumentGroups)
            if (instrumentIds.length == 1)
              _instrumentItem(instrumentIds.single, visibleInstrumentIds)
            else
              AppMenuItem<MeasureMenuResult>(
                label: groupName,
                children: [
                  for (final id in instrumentIds)
                    _instrumentItem(id, visibleInstrumentIds),
                ],
              ),
        ],
      ),
    ],
  );
}

AppMenuItem<MeasureMenuResult> _instrumentItem(
  String id,
  Set<String> visibleInstrumentIds,
) {
  final DrumInstrument instrument = DrumKit.requireById(id);
  return AppMenuItem<MeasureMenuResult>(
    value: MeasureMenuResult(MeasureMenuAction.addInstrument, instrumentId: id),
    label: instrument.name,
    enabled: !visibleInstrumentIds.contains(id),
  );
}
