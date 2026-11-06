import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../playback/presentation/playback_controller.dart';
import '../controllers/editor_controller.dart';
import '../painters/staff_painter.dart';

/// Нотное представление всей партии; выбор головки передаётся общему controller.
class ScoreView extends ConsumerStatefulWidget {
  const ScoreView({super.key, required this.onMeasureTimeRequest});
  final void Function(String measureId, Offset globalPosition)
  onMeasureTimeRequest;

  @override
  ConsumerState<ScoreView> createState() => _ScoreViewState();
}

class _ScoreViewState extends ConsumerState<ScoreView> {
  String? _hoveredTimeSignatureMeasureId;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorControllerProvider);
    final playback = ref.watch(playbackProvider);
    final painter = StaffPainter(
      pattern: state.scorePattern,
      palette: context.studio,
      grid: state.grid,
      selection: state.selection,
      zoom: state.zoom,
      voicing: state.voicing,
      hoveredTimeSignatureMeasureId: _hoveredTimeSignatureMeasureId,
      playTick: playback.playing ? playback.tick : null,
    );
    return Semantics(
      label:
          'Drum score. ${state.voicing.description}. Instruments selected in Kit are included.',
      child: Padding(
        padding: EdgeInsets.only(
          left: context.isCompact ? 0 : 120,
          right: context.isCompact ? 0 : 24,
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: MouseRegion(
            onHover: (event) {
              final measureId = painter.timeSignatureMeasureAt(
                event.localPosition,
              );
              if (measureId != _hoveredTimeSignatureMeasureId) {
                setState(() => _hoveredTimeSignatureMeasureId = measureId);
              }
            },
            onExit: (_) {
              if (_hoveredTimeSignatureMeasureId != null) {
                setState(() => _hoveredTimeSignatureMeasureId = null);
              }
            },
            child: GestureDetector(
              onSecondaryTapDown: (details) {
                final measureId = painter.measureAt(details.localPosition);
                if (measureId != null) {
                  widget.onMeasureTimeRequest(
                    measureId,
                    details.globalPosition,
                  );
                }
              },
              onTapUp: (details) {
                final timeSignatureMeasureId = painter.timeSignatureMeasureAt(
                  details.localPosition,
                );
                if (timeSignatureMeasureId != null) {
                  widget.onMeasureTimeRequest(
                    timeSignatureMeasureId,
                    details.globalPosition,
                  );
                  return;
                }
                final note = painter.noteAt(details.localPosition);
                if (note != null) {
                  ref
                      .read(editorControllerProvider.notifier)
                      .selectNote(
                        measureId: note.measureId,
                        noteId: note.noteId,
                      );
                } else {
                  final measureId = painter.measureAt(details.localPosition);
                  if (measureId != null) {
                    ref
                        .read(editorControllerProvider.notifier)
                        .selectMeasure(measureId);
                  }
                }
              },
              child: CustomPaint(
                key: const Key('staff-score'),
                painter: painter,
                size: Size(painter.width, StaffPainter.height),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
