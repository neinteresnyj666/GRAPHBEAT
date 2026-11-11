import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/widgets/app_context_menu.dart';
import '../../domain/entities/instrument.dart';
import 'studio_menu.dart';

enum MeasureMenuAction { add, delete, addInstrument }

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
  required bool canDelete,
  required Set<String> visibleInstrumentIds,
}) {
  final StudioPalette palette = Theme.of(context).extension<StudioPalette>()!;
  final MeasureMenuResult addMeasure = const MeasureMenuResult(
    MeasureMenuAction.add,
  );
  final MeasureMenuResult deleteMeasure = const MeasureMenuResult(
    MeasureMenuAction.delete,
  );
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
        value: addMeasure,
        label: 'Add measure',
        icon: Icons.add_circle_outline_rounded,
        accent: studioMenuAccent,
      ),
      AppMenuItem<MeasureMenuResult>(
        value: deleteMeasure,
        label: 'Delete measure',
        icon: Icons.delete_outline_rounded,
        enabled: canDelete,
        destructive: true,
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
