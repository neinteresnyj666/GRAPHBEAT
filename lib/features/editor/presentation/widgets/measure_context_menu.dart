import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/widgets/app_context_menu.dart';
import '../../domain/entities/instrument.dart';
import 'studio_menu.dart';

enum MeasureMenuAction {
  addInstrument,
  setSection,
  duplicateSection,
  editTeacherNote,
}

enum SheetMeasureAction { addAfter, delete }

Future<SheetMeasureAction?> showSheetMeasureContextMenu({
  required BuildContext context,
  required Offset globalPosition,
  required bool canDelete,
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
        value: SheetMeasureAction.addAfter,
        label: 'Add measure after',
        icon: Icons.add_rounded,
        accent: studioMenuAccent,
      ),
      AppMenuItem<SheetMeasureAction>(
        value: SheetMeasureAction.delete,
        label: 'Delete measure',
        icon: Icons.delete_outline_rounded,
        destructive: true,
        enabled: canDelete,
      ),
    ],
  );
}

class MeasureMenuResult {
  const MeasureMenuResult(
    this.action, {
    this.instrumentId,
    this.sectionName,
    this.clearSection = false,
  });

  final MeasureMenuAction action;
  final String? instrumentId;
  final String? sectionName;
  final bool clearSection;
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
  String? currentSection,
  bool hasTeacherNote = false,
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
      AppMenuItem<MeasureMenuResult>(
        value: const MeasureMenuResult(MeasureMenuAction.editTeacherNote),
        label: hasTeacherNote ? 'Edit teacher note' : 'Add teacher note',
        icon: Icons.sticky_note_2_outlined,
      ),
      AppMenuItem<MeasureMenuResult>(
        label: 'Section',
        icon: Icons.segment_rounded,
        children: [
          if (currentSection != null)
            const AppMenuItem<MeasureMenuResult>(
              value: MeasureMenuResult(MeasureMenuAction.duplicateSection),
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
            AppMenuItem<MeasureMenuResult>(
              value: MeasureMenuResult(
                MeasureMenuAction.setSection,
                sectionName: name,
              ),
              label: name,
              enabled: currentSection != name,
            ),
          if (currentSection != null)
            const AppMenuItem<MeasureMenuResult>(
              value: MeasureMenuResult(
                MeasureMenuAction.setSection,
                clearSection: true,
              ),
              label: 'Clear section',
              icon: Icons.remove_circle_outline_rounded,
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
