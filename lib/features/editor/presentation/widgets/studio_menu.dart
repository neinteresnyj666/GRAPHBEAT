import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';

/// Общие метрики всплывающих меню редактора.
///
/// Меню инструментов в левой колонке и контекстные меню, открываемые на сетке,
/// должны читаться как одна поверхность: одинаковые фон, рамка, высота строки и
/// подсветка. Поэтому токены живут в одном месте, а не копируются в каждом меню.
const double studioMenuItemHeight = 38;

/// Акцент положительного действия (добавить/вставить). Совпадает с цветом
/// пункта «Add instrument» в меню инструментов.
const Color studioMenuAccent = Color(0xFF65D6C5);

/// Меню, раскрываемое рядом с якорем (кнопкой или точкой указателя).
///
/// [alignment] задаёт сторону, в которую растёт меню относительно якоря:
/// `topEnd` — влево от кнопки панели, `topStart` — вправо от точки ПКМ.
/// [maximumHeight] ограничивает высоту, чтобы меню не выходило за экран.
MenuStyle studioMenuStyle(
  StudioPalette palette, {
  AlignmentGeometry alignment = AlignmentDirectional.topEnd,
  double? maximumHeight,
  Size minimumSize = const Size(140, 0),
}) => MenuStyle(
  backgroundColor: WidgetStatePropertyAll(palette.surfaceElevated),
  surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
  elevation: const WidgetStatePropertyAll(0),
  padding: const WidgetStatePropertyAll(
    EdgeInsets.symmetric(horizontal: 6, vertical: 6),
  ),
  minimumSize: WidgetStatePropertyAll(minimumSize),
  maximumSize: maximumHeight == null
      ? null
      : WidgetStatePropertyAll(Size(double.infinity, maximumHeight)),
  alignment: alignment,
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.md),
      side: BorderSide(color: palette.borderStrong),
    ),
  ),
);

/// Строка меню: та же высота и отступы, что у пунктов меню инструментов.
ButtonStyle studioMenuButtonStyle(
  StudioPalette palette, {
  Size minimumSize = const Size(128, studioMenuItemHeight),
}) => ButtonStyle(
  minimumSize: WidgetStatePropertyAll(minimumSize),
  fixedSize: const WidgetStatePropertyAll(
    Size.fromHeight(studioMenuItemHeight),
  ),
  padding: const WidgetStatePropertyAll(
    EdgeInsets.symmetric(horizontal: 10, vertical: 0),
  ),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  alignment: Alignment.centerLeft,
  foregroundColor: WidgetStateProperty.resolveWith((states) {
    if (states.contains(WidgetState.disabled)) return palette.textDisabled;
    return palette.textPrimary;
  }),
  backgroundColor: WidgetStateProperty.resolveWith((states) {
    if (states.contains(WidgetState.hovered) ||
        states.contains(WidgetState.focused)) {
      return palette.hoverOverlay;
    }
    return Colors.transparent;
  }),
  overlayColor: const WidgetStatePropertyAll(Colors.transparent),
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.sm)),
  ),
);
