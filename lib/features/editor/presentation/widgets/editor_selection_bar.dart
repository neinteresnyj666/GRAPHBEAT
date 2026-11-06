import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';

/// Empty lower panel reserved for future editor controls.
class EditorSelectionBar extends StatelessWidget {
  const EditorSelectionBar({super.key});

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    return Container(
      width: double.infinity,
      height: 42,
      margin: EdgeInsets.symmetric(horizontal: context.isCompact ? 10 : 18),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(8),
      ),
    );
  }
}
