import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/instrument.dart';
import '../../domain/entities/staff_voicing.dart';
import '../controllers/editor_controller.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../layout/notation_geometry.dart';
import 'grid_drag_handle.dart';

/// Закреплённые подписи инструментов; высота каждой строки строго совпадает
/// с геометрией сетки. Рамка внутри строки не сдвигает центр относительно ромба.
class InstrumentRail extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorControllerProvider);
    final controller = ref.read(editorControllerProvider.notifier);
    return SizedBox(
      width: geometry.rowLabelWidth,
      height: height ?? geometry.contentHeight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: geometry.gridTop,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Align(
                alignment: Alignment.bottomLeft,
                child: PopupMenuButton<StaffVoicing>(
                  tooltip: 'Score voicing',
                  onSelected: controller.setVoicing,
                  itemBuilder: (_) => [
                    for (final mode in StaffVoicing.values)
                      CheckedPopupMenuItem(
                        value: mode,
                        checked: state.voicing == mode,
                        child: Text(mode.label),
                      ),
                  ],
                  child: Container(
                    height: 52,
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      border: Border.all(color: palette.borderStrong),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'VOICING',
                          style: TextStyle(
                            fontSize: 9,
                            letterSpacing: .8,
                            color: palette.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  state.voicing.label,
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                            ),
                            const Icon(Icons.keyboard_arrow_down, size: 13),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          for (final instrument in geometry.instruments)
            SizedBox(
              height: geometry.rowHeight,
              child: GridDragHandle(
                group: 'instrument',
                id: instrument.id,
                label: instrument.name,
                onMove: controller.moveInstrument,
                child: PopupMenuButton<String>(
                  tooltip: 'Change ${instrument.name}',
                  onSelected: (target) =>
                      controller.replaceInstrument(instrument.id, target),
                  itemBuilder: (_) => [
                    for (final target in DrumKit.all)
                      PopupMenuItem(
                        value: target.id,
                        enabled: controller.canReplaceInstrument(
                          instrument.id,
                          target.id,
                        ),
                        child: Text(target.name),
                      ),
                  ],
                  child: Container(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 7,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                      border: Border.all(
                        color: palette.textSecondary,
                        width: 1,
                      ),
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
              ),
            ),
          SizedBox(
            height: 56,
            child: Center(
              child: PopupMenuButton<String>(
                tooltip: 'Visible instrument rows',
                onSelected: controller.toggleInstrument,
                itemBuilder: (_) => [
                  for (final instrument in DrumKit.all)
                    CheckedPopupMenuItem(
                      value: instrument.id,
                      checked: state.visibleInstrumentIds.contains(
                        instrument.id,
                      ),
                      enabled:
                          state.visibleInstrumentIds.length > 1 ||
                          !state.visibleInstrumentIds.contains(instrument.id),
                      child: Text(instrument.name),
                    ),
                ],
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(
                    Icons.add_rounded,
                    size: 32,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
