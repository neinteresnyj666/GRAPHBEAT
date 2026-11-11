import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/widgets/app_context_menu.dart';
import 'studio_menu.dart';

enum MeasureMenuAction { add, delete }

/// Меню пустого места сетки: открывается правой кнопкой по такту, у которого
/// нет ноты под указателем.
///
/// Оформление и анимация задаются общими токенами [studioMenuStyle] и
/// [studioMenuButtonStyle], поэтому меню выглядит и раскрывается так же, как
/// меню инструментов в левой колонке.
Future<MeasureMenuAction?> showMeasureContextMenu({
  required BuildContext context,
  required Offset globalPosition,
  required bool canDelete,
}) {
  final StudioPalette palette = Theme.of(context).extension<StudioPalette>()!;
  return showAppContextMenu<MeasureMenuAction>(
    context: context,
    globalPosition: globalPosition,
    skin: AppContextMenuSkin(
      menu: studioMenuStyle(palette, alignment: AlignmentDirectional.topStart),
      item: studioMenuButtonStyle(palette),
    ),
    items: <AppMenuItem<MeasureMenuAction>>[
      AppMenuItem<MeasureMenuAction>(
        value: MeasureMenuAction.add,
        label: 'Add measure',
        icon: Icons.add_circle_outline_rounded,
        accent: studioMenuAccent,
      ),
      AppMenuItem<MeasureMenuAction>(
        value: MeasureMenuAction.delete,
        label: 'Delete measure',
        icon: Icons.delete_outline_rounded,
        enabled: canDelete,
        destructive: true,
      ),
    ],
  );
}
