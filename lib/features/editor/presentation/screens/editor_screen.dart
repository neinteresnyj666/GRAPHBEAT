import 'dart:async';

import '../../../../app/widgets/studio_backdrop.dart';
import '../widgets/score_view.dart';
import '../widgets/notation_sheet_view.dart';
import '../painters/staff_painter.dart';
import '../../../playback/presentation/playback_controller.dart';
import '../../../playback/presentation/standalone_metronome_screen.dart';
import '../../../rhythm_dictation/presentation/rhythm_dictation_screen.dart';
import '../../../practice/presentation/practice_screen.dart';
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
import '../../domain/entities/pattern.dart';
import '../../domain/entities/time_signature.dart';
import '../../domain/entities/tuplet_group.dart';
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
import '../widgets/roll_settings_dialog.dart';
import '../widgets/measure_time_menu.dart';
import '../widgets/project_name_dialog.dart';
import '../widgets/instrument_mixer_dialog.dart';
import '../widgets/tuplet_dialog.dart';
import '../../data/initial_pattern.dart';
import '../../../projects/presentation/project_tab_scope.dart';

class EditorScreen extends ConsumerStatefulWidget {
  const EditorScreen({super.key, this.tabsBar, this.focusNode});

  final Widget? tabsBar;
  final FocusNode? focusNode;

  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  bool _staffEditMode = false;
  bool _sheetView = false;
  bool _projectNameEditing = false;
  final GlobalKey _groupingPaletteKey = GlobalKey(
    debugLabel: 'note-grouping-palette',
  );

  @override
  Widget build(BuildContext context) {
    final WidgetRef ref = this.ref;
    final EditorState state = ref.watch(editorControllerProvider);
    final EditorController controller = ref.read(
      editorControllerProvider.notifier,
    );
    final StudioPalette palette = context.studio;

    Future<void> saveProject() async {
      try {
        final pattern = ref.read(editorControllerProvider).pattern;
        await ref.read(projectRepositoryProvider).save(pattern);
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
      final NoteSelection target = NoteSelection(
        measureId: cell.measure.id,
        noteId: note.id,
      );
      final EditorState currentState = ref.read(editorControllerProvider);
      final bool noteIsSelected =
          currentState.selection == target ||
          currentState.selectedNotes.contains(target);
      if (!noteIsSelected) {
        controller.selectNote(measureId: cell.measure.id, noteId: note.id);
      }
      final bool createGraceFromSelection =
          noteIsSelected && currentState.selectedNotes.length > 1;
      final TupletGroup? tupletGroup = controller.tupletGroupForNote(
        measureId: cell.measure.id,
        noteId: note.id,
      );
      final NoteMenuAction? action = await showNoteContextMenu(
        context: context,
        globalPosition: globalPosition,
        note: note,
        instrument: instrument,
        hasTeacherComment: note.teacherComment != null,
        createGraceFromSelection: createGraceFromSelection,
        hasRoll: note.roll != null,
        tupletGroup: tupletGroup,
      );
      if (action == null) return;
      if (!context.mounted) return;
      switch (action) {
        case NoteMenuAction.normal:
          controller.setArticulation(NoteArticulation.normal);
        case NoteMenuAction.accent:
          controller.setArticulation(NoteArticulation.accent);
        case NoteMenuAction.ghost:
          controller.setArticulation(NoteArticulation.ghost);
        case NoteMenuAction.open:
          controller.setArticulation(NoteArticulation.open);
        case NoteMenuAction.clearTechnique:
          controller.setTechnique(DrumTechnique.standard);
        case NoteMenuAction.sideStick:
          controller.setTechnique(DrumTechnique.sideStick);
        case NoteMenuAction.rimshot:
          controller.setTechnique(DrumTechnique.rimshot);
        case NoteMenuAction.deadStroke:
          controller.setTechnique(DrumTechnique.deadStroke);
        case NoteMenuAction.halfOpen:
          controller.setTechnique(DrumTechnique.halfOpen);
        case NoteMenuAction.choked:
          controller.setTechnique(DrumTechnique.choked);
        case NoteMenuAction.singleRoll:
          controller.setRollSpec(
            RollSpec(
              kind: RollKind.singleStroke,
              strokeCount: _rollStrokeCount(note.durationTicks, 120),
            ),
          );
        case NoteMenuAction.doubleRoll:
          controller.setRollSpec(
            RollSpec(
              kind: RollKind.doubleStroke,
              strokeCount: _rollStrokeCount(note.durationTicks, 120),
            ),
          );
        case NoteMenuAction.tripleRoll:
          controller.setRollSpec(
            RollSpec(
              kind: RollKind.tripleStroke,
              strokeCount: _rollStrokeCount(note.durationTicks, 120),
            ),
          );
        case NoteMenuAction.configureRoll:
          final Set<NoteSelection> refs = noteIsSelected
              ? <NoteSelection>{
                  ...currentState.selectedNotes,
                  if (currentState.selection != null) currentState.selection!,
                }
              : <NoteSelection>{target};
          final List<DrumNote> eligibleNotes = <DrumNote>[
            for (final NoteSelection ref in refs)
              if (currentState.pattern
                      .measureById(ref.measureId)
                      ?.noteById(ref.noteId)
                  case final DrumNote selectedNote)
                if (<InstrumentFamily>{
                  InstrumentFamily.snare,
                  InstrumentFamily.tom,
                }.contains(
                  DrumKit.requireById(selectedNote.instrumentId).family,
                ))
                  selectedNote,
          ];
          final int shortestDuration = eligibleNotes.isEmpty
              ? note.durationTicks
              : eligibleNotes
                    .map((DrumNote selectedNote) => selectedNote.durationTicks)
                    .reduce((int a, int b) => a < b ? a : b);
          final RollSpec? roll = await showRollSettingsDialog(
            context: context,
            maxDurationTicks: shortestDuration,
            initial: note.roll,
          );
          if (roll != null && context.mounted) controller.setRollSpec(roll);
        case NoteMenuAction.buzzRoll:
          controller.setRollSpec(
            RollSpec(
              kind: RollKind.buzz,
              strokeCount: _rollStrokeCount(note.durationTicks, 60, minimum: 4),
            ),
          );
        case NoteMenuAction.clearRoll:
          controller.setRollSpec(null);
        case NoteMenuAction.flam:
          if (createGraceFromSelection) {
            controller.createGraceFromSelection(GraceGroupKind.flam);
          } else {
            controller.setGraceGroup(GraceGroupKind.flam);
          }
        case NoteMenuAction.drag:
          if (createGraceFromSelection) {
            controller.createGraceFromSelection(GraceGroupKind.drag);
          } else {
            controller.setGraceGroup(GraceGroupKind.drag);
          }
        case NoteMenuAction.ruff:
          if (createGraceFromSelection) {
            controller.createGraceFromSelection(GraceGroupKind.ruff);
          } else {
            controller.setGraceGroup(GraceGroupKind.ruff);
          }
        case NoteMenuAction.clearGraceGroup:
          controller.setGraceGroup(null);
        case NoteMenuAction.stickingRight:
          controller.setSticking(StickingHand.right);
        case NoteMenuAction.stickingLeft:
          controller.setSticking(StickingHand.left);
        case NoteMenuAction.clearSticking:
          controller.setSticking(null);
        case NoteMenuAction.editTuplet:
          if (tupletGroup == null) break;
          final TupletSettings? settings = await showTupletDialog(
            context: context,
            initial: TupletSettings.fromGroup(tupletGroup),
          );
          if (settings != null && context.mounted) {
            final bool updated = controller.updateTupletGroupForSelection(
              actualCount: settings.actualCount,
              normalCount: settings.normalCount,
              normalUnitTicks: settings.unitTicks,
              preserveDurations: settings.preserveDurations,
              beamPolicy: settings.beamPolicy,
            );
            if (!updated) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'The tuplet cannot fit here or would overlap another event.',
                  ),
                ),
              );
            }
          }
        case NoteMenuAction.removeTuplet:
          controller.removeTupletGroupForSelection();
        case NoteMenuAction.delete:
          controller.removeNote(measureId: cell.measure.id, noteId: note.id);
        case NoteMenuAction.teacherComment:
          final TextEditingController input = TextEditingController(
            text: note.teacherComment ?? '',
          );
          final String? comment = await showDialog<String>(
            context: context,
            builder: (BuildContext dialogContext) => AlertDialog(
              title: Text(
                note.teacherComment == null
                    ? 'Add note comment'
                    : 'Edit note comment',
              ),
              content: SizedBox(
                width: 380,
                child: TextField(
                  controller: input,
                  autofocus: true,
                  maxLength: 1000,
                  minLines: 3,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    hintText: 'Feedback for this hit',
                  ),
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                if (note.teacherComment != null)
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, ''),
                    child: const Text('Clear'),
                  ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, input.text),
                  child: const Text('Save'),
                ),
              ],
            ),
          );
          input.dispose();
          if (comment != null && context.mounted) {
            controller.setNoteTeacherComment(
              measureId: cell.measure.id,
              noteId: note.id,
              comment: comment,
            );
          }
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

    Future<void> commitProjectName(String name) async {
      final String current = ref.read(editorControllerProvider).pattern.name;
      if (name.trim().isEmpty || name.trim() == current) return;
      final ProjectNameAction? action = await showProjectNameDialog(
        context: context,
        currentName: current,
        nextName: name.trim(),
      );
      if (action == null || !context.mounted) return;
      switch (action) {
        case ProjectNameAction.rename:
          controller.rename(name);
        case ProjectNameAction.createNew:
          final DrumPattern pattern = createEmptyPattern(name);
          final ProjectTabsScope? tabs = ProjectTabsScope.maybeOf(context);
          if (tabs != null) {
            tabs.openProject(pattern);
          } else {
            controller.openPattern(pattern);
          }
      }
    }

    Future<void> openStandaloneMetronome() async {
      await ref.read(playbackProvider.notifier).stop();
      if (!context.mounted) return;
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              ProviderScope(child: const StandaloneMetronomeScreen()),
        ),
      );
    }

    Future<void> openRhythmDictation() async {
      await ref.read(playbackProvider.notifier).stop();
      if (!context.mounted) return;
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => ProviderScope(child: const RhythmDictationScreen()),
        ),
      );
    }

    Future<void> openPractice() async {
      final DrumPattern source = ref.read(editorControllerProvider).pattern;
      await ref.read(playbackProvider.notifier).stop();
      if (!context.mounted) return;
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute<void>(builder: (_) => PracticeScreen(source: source)),
      );
    }

    return CallbackShortcuts(
      bindings: _projectNameEditing
          ? const <ShortcutActivator, VoidCallback>{}
          : <ShortcutActivator, VoidCallback>{
              const SingleActivator(LogicalKeyboardKey.keyS, control: true):
                  saveProject,
              const SingleActivator(LogicalKeyboardKey.keyS, meta: true):
                  saveProject,
              const SingleActivator(LogicalKeyboardKey.space): () {
                ref.read(playbackProvider.notifier).toggle();
              },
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
              const SingleActivator(
                LogicalKeyboardKey.keyZ,
                meta: true,
                shift: true,
              ): controller.redo,
              const SingleActivator(LogicalKeyboardKey.keyY, control: true):
                  controller.redo,
              const SingleActivator(LogicalKeyboardKey.keyY, meta: true):
                  controller.redo,
              const SingleActivator(
                LogicalKeyboardKey.keyC,
                control: true,
              ): () {
                controller.copySelectedNotes();
              },
              const SingleActivator(LogicalKeyboardKey.keyC, meta: true): () {
                controller.copySelectedNotes();
              },
              const SingleActivator(
                LogicalKeyboardKey.keyX,
                control: true,
              ): () {
                controller.cutSelectedNotes();
              },
              const SingleActivator(LogicalKeyboardKey.keyX, meta: true): () {
                controller.cutSelectedNotes();
              },
              const SingleActivator(
                LogicalKeyboardKey.keyV,
                control: true,
              ): () {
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
        focusNode: widget.focusNode,
        autofocus: widget.focusNode == null,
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
                    onOpenMetronome: () {
                      unawaited(openStandaloneMetronome());
                    },
                    onOpenRhythmDictation: () {
                      unawaited(openRhythmDictation());
                    },
                    onOpenPractice: () {
                      unawaited(openPractice());
                    },
                    onOpenMixer: () {
                      unawaited(
                        showInstrumentMixer(
                          context,
                          state: ref.read(editorControllerProvider),
                          controller: controller,
                        ),
                      );
                    },
                    onRename: (String name) {
                      unawaited(commitProjectName(name));
                    },
                    onNameEditingChanged: (bool editing) {
                      if (_projectNameEditing == editing) return;
                      setState(() => _projectNameEditing = editing);
                    },
                  ),
                  if (widget.tabsBar case final Widget bar) bar,
                  AppToolbar(
                    height: 56,
                    color: Colors.transparent,
                    padding: EdgeInsets.symmetric(
                      horizontal: context.isCompact ? AppSpacing.md : 28,
                    ),
                    child: EditorScoreHeader(
                      state: state,
                      onTempoChanged: controller.setTempo,
                      onVoicingChanged: controller.setVoicing,
                      onVariationChanged: controller.switchVariation,
                      onVariationCreate: controller.createVariation,
                      onVariationCreateFromSelection:
                          controller.createVariationFromSelection,
                      onVariationRename: controller.renameVariation,
                      onVariationDelete: controller.deleteVariation,
                      staffEditing: _staffEditMode,
                      sheetView: _sheetView,
                      onSheetViewChanged: (bool sheet) {
                        if (_sheetView == sheet) return;
                        setState(() {
                          _sheetView = sheet;
                          if (sheet) _staffEditMode = false;
                        });
                        if (sheet) controller.clearGridInsertionCursor();
                      },
                      onEditSelectedMeasure: () => setState(() {
                        _sheetView = false;
                        _staffEditMode = false;
                      }),
                      groupingPaletteKey: _groupingPaletteKey,
                      selectedCount: <NoteSelection>{
                        ...state.selectedNotes,
                        if (state.selection != null) state.selection!,
                      }.length,
                      onGroupingDirective: controller.setBeamDirective,
                      onCreateTuplet: (TupletSettings settings) {
                        final bool created = controller
                            .createTupletFromSelection(
                              actualCount: settings.actualCount,
                              normalCount: settings.normalCount,
                              normalUnitTicks: settings.unitTicks,
                              preserveDurations: settings.preserveDurations,
                              beamPolicy: settings.beamPolicy,
                            );
                        if (!created && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'These notes cannot fit in that tuplet. Adjust the selection or ratio.',
                              ),
                            ),
                          );
                        }
                      },

                      onZoomIn: controller.zoomIn,
                      onZoomOut: controller.zoomOut,
                      onZoomReset: () => controller.setZoomPercent(100),
                    ),
                  ),
                  Expanded(
                    child: _ScoreAndGrid(
                      pattern: state.scorePattern,
                      zoom: state.zoom,
                      onZoomStep: (int steps) => controller.setZoomPercent(
                        ref.read(editorControllerProvider).zoomPercent +
                            steps * 10,
                      ),
                      selectedMeasureId: state.selectedMeasureId,
                      sheetView: _sheetView,
                      onMeasureSelected: (String measureId) {
                        controller.selectMeasure(
                          measureId,
                          preserveRangeSelection: true,
                        );
                        controller.clearGridInsertionCursor();
                      },
                      onEditMeasure: (String measureId) {
                        controller.selectMeasure(
                          measureId,
                          preserveRangeSelection: true,
                        );
                        controller.clearGridInsertionCursor();
                        setState(() {
                          _sheetView = false;
                          _staffEditMode = false;
                        });
                      },
                      onClearSelection: () {
                        controller.clearSelection();
                        controller.clearGridInsertionCursor();
                      },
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
                          unawaited(
                            ref
                                .read(playbackProvider.notifier)
                                .previewInstrument(cell.instrument),
                          );
                          controller.addNote(
                            measureId: cell.measure.id,
                            instrument: cell.instrument,
                            tick: cell.tick,
                          );
                        },
                        onCellContext: openNoteMenu,
                      ),
                      onMeasureTimeRequest: openMeasureMenu,
                      groupingPaletteKey: _groupingPaletteKey,
                      onStaffEditModeChanged: (editing) {
                        if (_staffEditMode == editing) return;
                        setState(() => _staffEditMode = editing);
                      },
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
    required this.pattern,
    required this.zoom,
    required this.onZoomStep,
    required this.selectedMeasureId,
    required this.sheetView,
    required this.onMeasureSelected,
    required this.onEditMeasure,
    required this.grid,
    required this.onMeasureTimeRequest,
    required this.onClearSelection,
    required this.onStaffEditModeChanged,
    required this.groupingPaletteKey,
  });
  final DrumPattern pattern;
  final double zoom;
  final ValueChanged<int> onZoomStep;
  final String selectedMeasureId;
  final bool sheetView;
  final ValueChanged<String> onMeasureSelected;
  final ValueChanged<String> onEditMeasure;
  final Widget grid;
  final VoidCallback onClearSelection;
  final ValueChanged<bool> onStaffEditModeChanged;
  final GlobalKey groupingPaletteKey;
  final void Function(String measureId, Offset globalPosition)
  onMeasureTimeRequest;
  @override
  State<_ScoreAndGrid> createState() => _ScoreAndGridState();
}

class _ScoreAndGridState extends State<_ScoreAndGrid> {
  bool _gridCollapsed = false;
  bool _collapseHandleHovered = false;

  Widget _scorePanel({required double staffVerticalOffset}) => SizedBox(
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
          child: ClipRect(
            child: Transform.translate(
              offset: Offset(0, staffVerticalOffset),
              child: ScoreView(
                onMeasureTimeRequest: widget.onMeasureTimeRequest,
                onStaffEditModeChanged: widget.onStaffEditModeChanged,
                groupingPaletteKey: widget.groupingPaletteKey,
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _bothPanels(double availableHeight) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Offstage(
          offstage: widget.sheetView,
          child: TickerMode(
            enabled: !widget.sheetView,
            child: _sequencerPanels(availableHeight),
          ),
        ),
        if (widget.sheetView)
          Positioned.fill(
            child: NotationSheetView(
              pattern: widget.pattern,
              zoom: widget.zoom,
              onZoomStep: widget.onZoomStep,
              selectedMeasureId: widget.selectedMeasureId,
              onMeasureSelected: widget.onMeasureSelected,
              onEditMeasure: widget.onEditMeasure,
              onMeasureContext: widget.onMeasureTimeRequest,
            ),
          ),
      ],
    );
  }

  Widget _sequencerPanels(double availableHeight) {
    const Duration duration = Duration(milliseconds: 320);
    const Curve curve = Curves.easeInOutCubic;
    final double gridHeight = (availableHeight - StaffPainter.height)
        .clamp(280, 1200)
        .toDouble();
    final double contentHeight = availableHeight < StaffPainter.height + 280
        ? StaffPainter.height + 280
        : availableHeight;
    final double centeredScoreTop =
        ((availableHeight - StaffPainter.height) / 2)
            .clamp(0, double.infinity)
            .toDouble();
    final double scoreTop = _gridCollapsed ? centeredScoreTop : 0;
    final bool compact =
        MediaQuery.sizeOf(context).width < AppBreakpoints.compact;
    final double gridTopInset = compact ? AppSpacing.sm : AppSpacing.md;
    final double staffTargetCenterY = _gridCollapsed
        ? StaffPainter.height / 2
        : (StaffPainter.height + gridTopInset) / 2 + 9;
    final double staffVerticalOffset =
        staffTargetCenterY - StaffPainter.staffCenterY;
    final double handleLeftInset = _gridCollapsed
        ? (compact ? AppSpacing.sm + 8 : 30)
        : (compact ? AppSpacing.sm + 2 : 22);
    final double handleTop = _gridCollapsed
        ? availableHeight - 36
        : StaffPainter.height + gridTopInset;

    return SingleChildScrollView(
      child: SizedBox(
        height: contentHeight,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            AnimatedPositioned(
              duration: duration,
              curve: curve,
              top: scoreTop,
              left: 0,
              right: 0,
              height: StaffPainter.height,
              child: _scorePanel(staffVerticalOffset: staffVerticalOffset),
            ),
            AnimatedPositioned(
              duration: duration,
              curve: curve,
              top: _gridCollapsed ? contentHeight : StaffPainter.height,
              left: 0,
              right: 0,
              height: _gridCollapsed ? 0 : gridHeight,
              child: ClipRect(child: widget.grid),
            ),
            AnimatedPositioned(
              duration: duration,
              curve: curve,
              top: handleTop,
              left: handleLeftInset,
              width: 38,
              height: 28,
              child: _collapseHandle(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _collapseHandle() {
    final StudioPalette palette = context.studio;
    return MouseRegion(
      onEnter: (_) => setState(() => _collapseHandleHovered = true),
      onExit: (_) => setState(() => _collapseHandleHovered = false),
      child: Semantics(
        button: true,
        label: _gridCollapsed
            ? 'Expand step sequencer'
            : 'Collapse step sequencer',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _gridCollapsed = !_gridCollapsed),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 38,
            height: 28,
            decoration: BoxDecoration(
              color: _gridCollapsed
                  ? (_collapseHandleHovered
                        ? palette.surfaceInteractive
                        : palette.surface.withValues(alpha: .66))
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: _gridCollapsed
                    ? palette.borderStrong.withValues(
                        alpha: _collapseHandleHovered ? .58 : .32,
                      )
                    : Colors.transparent,
              ),
            ),
            child: Icon(
              _gridCollapsed
                  ? Icons.expand_less_rounded
                  : Icons.expand_more_rounded,
              size: 27,
              shadows: _collapseHandleHovered && !_gridCollapsed
                  ? <Shadow>[
                      Shadow(
                        color: palette.textPrimary.withValues(alpha: .28),
                        blurRadius: 4.3,
                      ),
                      Shadow(
                        color: palette.textPrimary.withValues(alpha: .32),
                        blurRadius: 1.9,
                      ),
                    ]
                  : null,
              color: _collapseHandleHovered
                  ? palette.textPrimary
                  : palette.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => _bothPanels(constraints.maxHeight),
  );
}

int _rollStrokeCount(int durationTicks, int spacingTicks, {int minimum = 2}) {
  final int maximum = (durationTicks ~/ 40).clamp(2, 128).toInt();
  final int boundedMinimum = minimum.clamp(2, maximum).toInt();
  return (durationTicks ~/ spacingTicks).clamp(boundedMinimum, maximum).toInt();
}
