import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../domain/entities/time_signature.dart';

/// Opens the score's meter picker using the same anchored hover menus as the
/// instrument picker. The tiny anchor stays at the long-press location while
/// MenuAnchor handles submenu placement and transitions.
void showMeasureTimeMenu({
  required BuildContext context,
  required Offset globalPosition,
  required TimeSignature selected,
  required ValueChanged<TimeSignature> onSelected,
}) {
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _MeasureTimeMenuLayer(
      globalPosition: globalPosition,
      selected: selected,
      onSelected: onSelected,
      onDismiss: () {
        entry.remove();
        entry.dispose();
      },
    ),
  );
  Overlay.of(context).insert(entry);
}

class _MeasureTimeMenuLayer extends StatefulWidget {
  const _MeasureTimeMenuLayer({
    required this.globalPosition,
    required this.selected,
    required this.onSelected,
    required this.onDismiss,
  });

  final Offset globalPosition;
  final TimeSignature selected;
  final ValueChanged<TimeSignature> onSelected;
  final VoidCallback onDismiss;

  @override
  State<_MeasureTimeMenuLayer> createState() => _MeasureTimeMenuLayerState();
}

class _MeasureTimeMenuLayerState extends State<_MeasureTimeMenuLayer> {
  final MenuController _controller = MenuController();
  final MenuController _submenuController = MenuController();
  Timer? _closeTimer;
  bool _dismissed = false;

  StudioPalette get _palette => Theme.of(context).extension<StudioPalette>()!;

  void _onHover(bool hovering) {
    _closeTimer?.cancel();
    if (!hovering) {
      _closeTimer = Timer(const Duration(milliseconds: 250), () {
        if (!mounted) return;
        if (_controller.isOpen) {
          _controller.close();
        } else {
          _dismiss();
        }
      });
    }
  }

  void _dismiss() {
    if (_dismissed) return;
    _dismissed = true;
    _closeTimer?.cancel();
    widget.onDismiss();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_controller.isOpen) {
        _controller.open(position: const Offset(14, 0));
      }
    });
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = _palette;
    final rootMenuStyle = _menuStyle(
      palette,
      alignment: AlignmentDirectional.topStart,
    );
    final submenuStyle = _menuStyle(
      palette,
      alignment: AlignmentDirectional.topEnd,
    );
    final buttonStyle = _menuButtonStyle(palette);

    return Positioned(
      left: widget.globalPosition.dx - 7,
      top: widget.globalPosition.dy - 7,
      child: MouseRegion(
        onEnter: (_) => _onHover(true),
        onExit: (_) => _onHover(false),
        child: MenuAnchor(
          controller: _controller,
          style: rootMenuStyle,
          animated: true,
          onClose: _dismiss,
          menuChildren: [
            MenuAnchor(
              controller: _submenuController,
              style: submenuStyle,
              alignmentOffset: const Offset(12, 0),
              animated: true,
              menuChildren: [
                for (final signature in TimeSignature.presets)
                  MenuItemButton(
                    onHover: _onHover,
                    onPressed: () {
                      _closeTimer?.cancel();
                      final onSelected = widget.onSelected;
                      _controller.close();
                      onSelected(signature);
                    },
                    style: buttonStyle,
                    leadingIcon: signature == widget.selected
                        ? const Icon(Icons.check_rounded, size: 16)
                        : const SizedBox(width: 16),
                    child: Text(signature.label),
                  ),
              ],
              builder: (context, submenu, child) => MouseRegion(
                onEnter: (_) {
                  _onHover(true);
                  submenu.open();
                },
                onExit: (_) => _onHover(false),
                child: MenuItemButton(
                  onPressed: null,
                  onHover: _onHover,
                  style: buttonStyle,
                  trailingIcon: Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: palette.textSecondary,
                  ),
                  child: const Text('Time'),
                ),
              ),
            ),
          ],
          builder: (context, controller, child) =>
              const SizedBox.square(dimension: 14),
        ),
      ),
    );
  }
}

MenuStyle _menuStyle(
  StudioPalette palette, {
  AlignmentGeometry alignment = AlignmentDirectional.topEnd,
}) => MenuStyle(
  backgroundColor: WidgetStatePropertyAll(palette.surfaceElevated),
  surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
  elevation: const WidgetStatePropertyAll(0),
  padding: const WidgetStatePropertyAll(
    EdgeInsets.symmetric(horizontal: 6, vertical: 6),
  ),
  minimumSize: const WidgetStatePropertyAll(Size(140, 0)),
  alignment: alignment,
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.md),
      side: BorderSide(color: palette.borderStrong),
    ),
  ),
);

ButtonStyle _menuButtonStyle(StudioPalette palette) => ButtonStyle(
  minimumSize: const WidgetStatePropertyAll(Size(128, 38)),
  fixedSize: const WidgetStatePropertyAll(Size.fromHeight(38)),
  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  alignment: Alignment.centerLeft,
  foregroundColor: WidgetStatePropertyAll(palette.textPrimary),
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
