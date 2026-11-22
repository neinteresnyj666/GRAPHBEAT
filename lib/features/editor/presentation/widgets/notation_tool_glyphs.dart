import 'package:flutter/material.dart';

/// The user supplied the exact pictogram used for breaking secondary beams.
/// Keep the source artwork intact and tint only its transparent pixels.
class BreakSecondaryBeamGlyph extends StatelessWidget {
  const BreakSecondaryBeamGlyph({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/icons/break_secondary_beams.png',
    width: 22,
    height: 22,
    fit: BoxFit.contain,
    color: color,
    filterQuality: FilterQuality.high,
  );
}
