import 'app_menu_anchor.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';

/// A compact menu measured from its own control, opened at its lower edge.
class AttachedPopupMenuButton<T> extends StatefulWidget {
  const AttachedPopupMenuButton({
    super.key,
    required this.child,
    required this.itemBuilder,
    required this.onSelected,
    this.tooltip,
    this.menuWidth,
  });
  final Widget child;
  final PopupMenuItemBuilder<T> itemBuilder;
  final ValueChanged<T> onSelected;
  final String? tooltip;
  final double? menuWidth;
  @override
  State<AttachedPopupMenuButton<T>> createState() =>
      _AttachedPopupMenuButtonState<T>();
}

class _AttachedPopupMenuButtonState<T>
    extends State<AttachedPopupMenuButton<T>> {
  final _menu = MenuController();
  final _key = GlobalKey();
  double _width = 160, _height = 300;
  void _open() {
    if (_menu.isOpen) {
      _menu.close();
      return;
    }
    final box = _key.currentContext!.findRenderObject()! as RenderBox;
    setState(() {
      _width = math.max(box.size.width, widget.menuWidth ?? 0);
      _height = math.max(
        40,
        math.min(
          320,
          MediaQuery.sizeOf(context).height -
              box.localToGlobal(Offset(0, box.size.height)).dy -
              8,
        ),
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _menu.open(position: Offset(0, box.size.height + 4));
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<StudioPalette>()!;
    final entries = widget.itemBuilder(context);
    return AppMenuAnchor(
      controller: _menu,
      animated: true,
      style: MenuStyle(
        // Flat, compact dropdown surface used by the editor's voicing,
        // variation, playback and library filter controls.
        backgroundColor: WidgetStatePropertyAll(palette.surfaceElevated),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 2),
        ),
        minimumSize: WidgetStatePropertyAll(Size(_width, 0)),
        maximumSize: WidgetStatePropertyAll(Size(_width, _height)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(7),
            side: BorderSide(color: palette.borderStrong),
          ),
        ),
      ),
      menuChildren: [
        for (final entry in entries)
          if (entry is PopupMenuDivider)
            Divider(height: 7, color: palette.border)
          else if (entry is PopupMenuItem<T>)
            MenuItemButton(
              onPressed: entry.enabled && entry.value != null
                  ? () {
                      _menu.close();
                      widget.onSelected(entry.value as T);
                    }
                  : null,
              style: ButtonStyle(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                ),
                minimumSize: WidgetStatePropertyAll(Size(_width, 30)),
                maximumSize: WidgetStatePropertyAll(
                  Size(_width, double.infinity),
                ),
                textStyle: const WidgetStatePropertyAll(
                  TextStyle(fontFamily: 'Inter', fontSize: 12),
                ),
                foregroundColor: WidgetStateProperty.resolveWith(
                  (s) => s.contains(WidgetState.disabled)
                      ? palette.textDisabled
                      : palette.textPrimary,
                ),
                backgroundColor: WidgetStateProperty.resolveWith(
                  (s) =>
                      s.contains(WidgetState.hovered) ||
                          s.contains(WidgetState.focused)
                      ? palette.surfaceInteractive
                      : palette.canvas,
                ),
              ),
              child: SizedBox(
                width: math.max(1, _width - 20),
                child: Row(
                  children: [
                    Expanded(
                      child: DefaultTextStyle(
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          color: entry.enabled
                              ? palette.textPrimary
                              : palette.textDisabled,
                        ),
                        maxLines: 4,
                        softWrap: true,
                        child: entry.child ?? const SizedBox(),
                      ),
                    ),
                    if (entry is CheckedPopupMenuItem<T> && entry.checked)
                      const Icon(Icons.check_rounded, size: 12),
                  ],
                ),
              ),
            ),
      ],
      builder: (context, controller, child) => Semantics(
        button: true,
        label: widget.tooltip,
        child: InkWell(
          key: _key,
          borderRadius: BorderRadius.circular(7),
          onTap: _open,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Library filters have their label outside the field, with stable breathing room.
class StudioDropdownField<T> extends StatelessWidget {
  const StudioDropdownField({
    super.key,
    this.initialValue,
    required this.items,
    required this.onChanged,
    this.decoration = const InputDecoration(),
    this.isDense = true,
  });
  final T? initialValue;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final InputDecoration decoration;
  final bool isDense;
  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<StudioPalette>()!;
    final selected = items.where((i) => i.value == initialValue).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (decoration.labelText != null) ...[
          Text(
            decoration.labelText!,
            style: TextStyle(fontSize: 10, color: palette.textSecondary),
          ),
          const SizedBox(height: 6),
        ],
        AttachedPopupMenuButton<int>(
          tooltip: decoration.labelText,
          onSelected: (i) => onChanged?.call(items[i].value),
          itemBuilder: (_) => [
            for (var i = 0; i < items.length; i++)
              PopupMenuItem(
                value: i,
                enabled: items[i].enabled,
                child: items[i].child,
              ),
          ],
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: palette.canvas,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: palette.borderStrong),
            ),
            child: Row(
              children: [
                Expanded(
                  child: DefaultTextStyle(
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      color: palette.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    child: selected?.child ?? const SizedBox(),
                  ),
                ),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: palette.textSecondary,
                  size: 16,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
