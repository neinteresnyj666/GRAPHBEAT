import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../layout/notation_geometry.dart';

/// Закреплённые подписи инструментов; высота каждой строки строго совпадает
/// с геометрией сетки. Рамка внутри строки не сдвигает центр относительно ромба.
class InstrumentRail extends StatelessWidget {
  const InstrumentRail({
    super.key,
    required this.geometry,
    required this.palette,
    this.height,
  });
  final NotationGeometry geometry;
  final StudioPalette palette;
  final double? height;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: geometry.rowLabelWidth,
    height: height ?? geometry.contentHeight,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: geometry.gridTop,
          child: Padding(
            padding: const EdgeInsets.only(left: 16, bottom: 16),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Text(
                'VOICE',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 1,
                  color: palette.textSecondary,
                ),
              ),
            ),
          ),
        ),
        for (final instrument in geometry.instruments)
          SizedBox(
            height: geometry.rowHeight,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.sm),
                border: Border.all(color: palette.textSecondary, width: 1),
              ),
              child: Text(
                instrument.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: geometry.isCompact ? 12 : 14,
                  fontWeight: FontWeight.w500,
                  color: palette.textPrimary,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
