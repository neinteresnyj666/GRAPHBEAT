import 'dart:async';

import '../../../../app/widgets/studio_backdrop.dart';
import '../widgets/score_view.dart';
import '../painters/staff_painter.dart';
import '../widgets/editor_tools.dart';
import '../../../playback/presentation/playback_controller.dart';
import '../../../projects/presentation/project_actions.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_toolbar.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/time_signature.dart';
import '../controllers/editor_controller.dart';
import '../controllers/editor_state.dart';
import '../layout/notation_geometry.dart';
import '../widgets/editor_masthead.dart';
import '../widgets/editor_score_header.dart';
import '../widgets/editor_selection_bar.dart';
import '../widgets/editor_status_bar.dart';
import '../widgets/editor_workspace.dart';
import '../widgets/help_dialog.dart';
import '../widgets/note_context_menu.dart';
import '../widgets/measure_time_menu.dart';

class EditorScreen extends ConsumerWidget {
  const EditorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EditorState state = ref.watch(editorControllerProvider);
    final EditorController controller = ref.read(
      editorControllerProvider.notifier,
    );
    final StudioPalette palette = context.studio;

    Future<void> saveProject() async {
      try {
        final pattern = ref.read(editorControllerProvider).pattern;
        await ref.read(projectDatabaseProvider).save(pattern);
        if (context.mounted) {
          ref.read(savedPatternProvider.notifier).mark(pattern);
        }
      } catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Could not save: $error')));
        }
      }
    }

    Future<void> requestTimeSignature(
      String measureId,
      TimeSignature signature,
    ) async {
      controller.selectMeasure(
        measureId,
        preserveRangeSelection:
            ref.read(editorControllerProvider).selectedMeasureId != measureId,
      );
      final current = ref.read(editorControllerProvider);
      if (signature == current.selectedTimeSignature) return;
      final int affected = controller.notesOutsideSelectedMeasure(signature);
      final int measureNumber = current.selectedMeasureIndex + 1;
      if (affected > 0) {
        final bool confirmed = await showAppConfirmation(
          context: context,
          title: 'Change to ${signature.label}?',
          description:
              '$affected ${affected == 1 ? 'hit no longer fits' : 'hits no longer fit'} '
              'in measure $measureNumber and will be removed. The change can be undone.',
          confirmLabel: 'Change meter',
          destructive: true,
        );
        if (!confirmed) return;
      }
      if (!context.mounted) return;
      controller.setSelectedTimeSignature(signature);
    }

    Future<void> openNoteMenu(NotationCell cell, Offset globalPosition) async {
      final DrumNote? note = cell.measure.noteAt(cell.instrument.id, cell.tick);
      final DrumInstrument? instrument = note == null
          ? null
          : DrumKit.byId(note.instrumentId);
      if (note == null || instrument == null) return;
      controller.selectNote(measureId: cell.measure.id, noteId: note.id);
      final NoteMenuAction? action = await showNoteContextMenu(
        context: context,
        globalPosition: globalPosition,
        note: note,
        instrument: instrument,
      );
      if (action == null) return;
      switch (action) {
        case NoteMenuAction.normal:
          controller.setArticulation(NoteArticulation.normal);
        case NoteMenuAction.accent:
          controller.setArticulation(NoteArticulation.accent);
        case NoteMenuAction.ghost:
          controller.setArticulation(NoteArticulation.ghost);
        case NoteMenuAction.open:
          controller.setArticulation(NoteArticulation.open);
        case NoteMenuAction.delete:
          controller.removeNote(measureId: cell.measure.id, noteId: note.id);
      }
    }

    void openMeasureMenu(String measureId, Offset globalPosition) {
      controller.selectMeasure(
        measureId,
        preserveRangeSelection:
            ref.read(editorControllerProvider).selectedMeasureId != measureId,
      );
      final measure = ref
          .read(editorControllerProvider)
          .pattern
          .measureById(measureId);
      if (measure == null) return;
      showMeasureTimeMenu(
        context: context,
        globalPosition: globalPosition,
        selected: measure.timeSignature,
        onSelected: (signature) {
          unawaited(requestTimeSignature(measureId, signature));
        },
      );
    }

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyS, control: true):
            saveProject,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): saveProject,
        const SingleActivator(LogicalKeyboardKey.space): () {
          ref.read(playbackProvider.notifier).toggle();
        },
        const SingleActivator(LogicalKeyboardKey.digit1): () =>
            controller.setPlacementDuration(960),
        const SingleActivator(LogicalKeyboardKey.digit2): () =>
            controller.setPlacementDuration(480),
        const SingleActivator(LogicalKeyboardKey.digit3): () =>
            controller.setPlacementDuration(240),
        const SingleActivator(LogicalKeyboardKey.digit4): () =>
            controller.setPlacementDuration(120),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            controller.moveSelectedNote(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            controller.moveSelectedNote(1),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
            controller.moveSelectedNoteRow(-1),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
            controller.moveSelectedNoteRow(1),
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
            controller.undo,
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true):
            controller.undo,
        const SingleActivator(
          LogicalKeyboardKey.keyZ,
          control: true,
          shift: true,
        ): controller.redo,
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true):
            controller.redo,
        const SingleActivator(LogicalKeyboardKey.keyY, control: true):
            controller.redo,
        const SingleActivator(LogicalKeyboardKey.keyY, meta: true):
            controller.redo,
        const SingleActivator(LogicalKeyboardKey.keyC, control: true): () {
          controller.copySelectedNotes();
        },
        const SingleActivator(LogicalKeyboardKey.keyC, meta: true): () {
          controller.copySelectedNotes();
        },
        const SingleActivator(LogicalKeyboardKey.keyX, control: true): () {
          controller.cutSelectedNotes();
        },
        const SingleActivator(LogicalKeyboardKey.keyX, meta: true): () {
          controller.cutSelectedNotes();
        },
        const SingleActivator(LogicalKeyboardKey.keyV, control: true): () {
          controller.pasteNotes();
        },
        const SingleActivator(LogicalKeyboardKey.keyV, meta: true): () {
          controller.pasteNotes();
        },
        const SingleActivator(LogicalKeyboardKey.delete): () {
          controller.removeSelectedNote();
        },
        const SingleActivator(LogicalKeyboardKey.backspace): () {
          controller.removeSelectedNote();
        },
        const SingleActivator(LogicalKeyboardKey.escape):
            controller.clearSelection,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: palette.background,
          body: SafeArea(
            child: StudioBackdrop(
              child: Column(
                children: <Widget>[
                  EditorMasthead(
                    state: state,
                    onUndo: controller.undo,
                    onRedo: controller.redo,
                    onShowHelp: () => showStudioHelp(context),
                  ),
                  AppToolbar(
                    height: 56,
                    color: Colors.transparent,
                    padding: EdgeInsets.symmetric(
                      horizontal: context.isCompact ? AppSpacing.md : 28,
                    ),
                    child: EditorScoreHeader(
                      state: state,
                      onTempoChanged: controller.setTempo,

                      onZoomIn: controller.zoomIn,
                      onZoomOut: controller.zoomOut,
                      onZoomReset: () => controller.setZoomPercent(100),
                    ),
                  ),
                  Expanded(
                    child: _ScoreAndGrid(
                      onClearSelection: controller.clearSelection,
                      grid: EditorWorkspace(
                        state: state,
                        onMeasureTap: (measureId) => controller.selectMeasure(
                          measureId,
                          preserveRangeSelection:
                              ref
                                  .read(editorControllerProvider)
                                  .selectedMeasureId !=
                              measureId,
                        ),
                        onCellTap: (NotationCell cell) {
                          controller.addNote(
                            measureId: cell.measure.id,
                            instrument: cell.instrument,
                            tick: cell.tick,
                          );
                        },
                        onCellContext: openNoteMenu,
                      ),
                      onMeasureTimeRequest: openMeasureMenu,
                    ),
                  ),
                  EditorSelectionBar(
                    onGridChanged: controller.setGrid,
                    onGridModeChanged: controller.setGridMode,
                  ),
                  const EditorStatusBar(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScoreAndGrid extends StatefulWidget {
  const _ScoreAndGrid({
    required this.grid,
    required this.onMeasureTimeRequest,
    required this.onClearSelection,
  });
  final Widget grid;
  final VoidCallback onClearSelection;
  final void Function(String measureId, Offset globalPosition)
  onMeasureTimeRequest;
  @override
  State<_ScoreAndGrid> createState() => _ScoreAndGridState();
}

class _ScoreAndGridState extends State<_ScoreAndGrid> {
  String view = 'both';

  Widget _scorePanel() => SizedBox(
    width: double.infinity,
    height: StaffPainter.height,
    child: Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onClearSelection,
            child: const SizedBox.expand(),
          ),
        ),
        Positioned.fill(
          child: ScoreView(onMeasureTimeRequest: widget.onMeasureTimeRequest),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    children: [
      // На desktop действия и режимы стоят на одной линии, как в референсе.
      // На телефоне команды получают отдельную прокручиваемую строку.
      LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 780;
          final modes = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in [
                ('both', 'Score + grid'),
                ('score', 'Score'),
                ('grid', 'Grid'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: TextButton(
                    onPressed: () => setState(() => view = item.$1),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(72, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      backgroundColor: view == item.$1
                          ? context.studio.textPrimary
                          : Colors.transparent,
                      foregroundColor: view == item.$1
                          ? context.studio.background
                          : context.studio.textPrimary,
                      side: BorderSide(
                        color: view == item.$1
                            ? context.studio.textPrimary
                            : context.studio.borderStrong,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: Text(item.$2),
                  ),
                ),
            ],
          );
          return Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? 12 : 28,
              6,
              compact ? 12 : 28,
              0,
            ),
            child: compact
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [modes, const EditorTools()],
                  )
                : Row(
                    children: [
                      modes,
                      const SizedBox(width: 32),
                      const Expanded(child: EditorTools()),
                    ],
                  ),
          );
        },
      ),
      Expanded(
        child: view == 'grid'
            ? widget.grid
            : view == 'score'
            ? SingleChildScrollView(child: _scorePanel())
            : LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    child: Column(
                      children: [
                        _scorePanel(),
                        SizedBox(
                          height: (constraints.maxHeight - StaffPainter.height)
                              .clamp(280, 1200)
                              .toDouble(),
                          child: widget.grid,
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    ],
  );
}
