import 'package:flutter/material.dart';

/// Shared high-density PNG artwork for the Home cards and edge dock.
class StudioModeIcon extends StatelessWidget {
  const StudioModeIcon({super.key, required this.index, required this.color});

  final int index;
  final Color color;

  static const _assets = <String>[
    'assets/icons/workspaces/editor.png',
    'assets/icons/workspaces/metronome.png',
    'assets/icons/workspaces/rhythm-trainer.png',
    'assets/icons/workspaces/practice.png',
  ];

  @override
  Widget build(BuildContext context) => Image.asset(
    _assets[index],
    fit: BoxFit.contain,
    filterQuality: FilterQuality.high,
    isAntiAlias: true,
    color: color,
    colorBlendMode: BlendMode.srcIn,
    excludeFromSemantics: true,
  );
}
