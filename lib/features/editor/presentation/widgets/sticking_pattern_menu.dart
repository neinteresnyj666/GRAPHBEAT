import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/widgets/app_context_menu.dart';
import '../../domain/entities/note.dart';
import 'studio_menu.dart';

enum StickingPatternPreset {
  alternatingRight,
  alternatingLeft,
  doubles,
  paradiddleRight,
  paradiddleLeft,
  sixStroke,
}

extension StickingPatternPresetValue on StickingPatternPreset {
  String get label => switch (this) {
    StickingPatternPreset.alternatingRight => 'Alternating (R L)',
    StickingPatternPreset.alternatingLeft => 'Alternating (L R)',
    StickingPatternPreset.doubles => 'Doubles (R R L L)',
    StickingPatternPreset.paradiddleRight => 'Paradiddle (R L R R)',
    StickingPatternPreset.paradiddleLeft => 'Paradiddle (L R L L)',
    StickingPatternPreset.sixStroke => 'Six stroke roll',
  };

  List<StickingHand> get hands => switch (this) {
    StickingPatternPreset.alternatingRight => const <StickingHand>[
      StickingHand.right,
      StickingHand.left,
    ],
    StickingPatternPreset.alternatingLeft => const <StickingHand>[
      StickingHand.left,
      StickingHand.right,
    ],
    StickingPatternPreset.doubles => const <StickingHand>[
      StickingHand.right,
      StickingHand.right,
      StickingHand.left,
      StickingHand.left,
    ],
    StickingPatternPreset.paradiddleRight => const <StickingHand>[
      StickingHand.right,
      StickingHand.left,
      StickingHand.right,
      StickingHand.right,
    ],
    StickingPatternPreset.paradiddleLeft => const <StickingHand>[
      StickingHand.left,
      StickingHand.right,
      StickingHand.left,
      StickingHand.left,
    ],
    StickingPatternPreset.sixStroke => const <StickingHand>[
      StickingHand.right,
      StickingHand.left,
      StickingHand.right,
      StickingHand.right,
      StickingHand.left,
      StickingHand.left,
    ],
  };
}

Future<StickingPatternPreset?> showStickingPatternMenu({
  required BuildContext context,
  required Offset globalPosition,
}) {
  final StudioPalette palette = Theme.of(context).extension<StudioPalette>()!;
  return showAppContextMenu<StickingPatternPreset>(
    context: context,
    globalPosition: globalPosition,
    items: <AppMenuItem<StickingPatternPreset>>[
      for (final StickingPatternPreset preset in StickingPatternPreset.values)
        AppMenuItem<StickingPatternPreset>(
          value: preset,
          label: preset.label,
          icon: Icons.back_hand_outlined,
        ),
    ],
    skin: AppContextMenuSkin(
      menu: studioMenuStyle(palette, alignment: AlignmentDirectional.topStart),
      item: studioMenuButtonStyle(palette),
    ),
  );
}
