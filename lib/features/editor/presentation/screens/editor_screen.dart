import '../../../../app/studio_navigation.dart';
import '../../../projects/presentation/project_tab_scope.dart';
import '../widgets/tuplet_menu.dart';
import '../widgets/sticking_assignment_dialog.dart';
import '../controllers/sticking_assignment.dart';
import '../widgets/rhythm_tools.dart';
import '../../domain/services/rhythmic_performance.dart';
import '../widgets/notation_settings_dialog.dart';

import 'dart:async';

import '../../../../app/widgets/studio_backdrop.dart';
import '../widgets/score_view.dart';
import '../widgets/notation_sheet_view.dart';
import '../painters/staff_painter.dart';
import '../../../playback/presentation/playback_controller.dart';
import '../../../playback/data/web_audio_engine.dart';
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
import '../../domain/entities/instrument.dart';
import '../../domain/entities/measure.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/pattern.dart';
import '../../domain/entities/staff_voicing.dart';
import '../../domain/entities/time_signature.dart';
import '../controllers/editor_controller.dart';
import '../controllers/editor_state.dart';
import '../layout/notation_geometry.dart';
import '../layout/sheet_page_layout.dart';
import '../widgets/editor_masthead.dart';
import '../widgets/editor_score_header.dart';
import '../widgets/editor_selection_bar.dart';
import '../widgets/editor_status_bar.dart';
import '../widgets/editor_workspace.dart';
import '../widgets/editor_structure_sidebar.dart';
import '../widgets/help_dialog.dart';
import '../widgets/note_context_menu.dart';
import '../widgets/measure_time_menu.dart';
import '../widgets/measure_context_menu.dart';
import '../widgets/project_name_dialog.dart';
import '../widgets/instrument_mixer_dialog.dart';
import '../widgets/notation_tools_dock.dart';
import '../../data/initial_pattern.dart';

class EditorScreen extends ConsumerStatefulWidget {
  const EditorScreen({
    super.key,
    this.tabsBar,
    this.focusNode,
    this.active = true,
  });

  final Widget? tabsBar;
  final FocusNode? focusNode;
  final bool active;

  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  bool _staffEditMode = false;
  bool _sheetView = true;
  bool _paginatedSheet = false;
  bool _editingPageLayout = false;
  int _pageZoomPercent = 100;
  String? _focusedMeasureId;
  bool _projectNameEditing = false;
  bool _toolRouteOpen = false;
  int? _zoomIndicatorPercent;
  Timer? _zoomIndicatorTimer;
  final int _resetGridZoomSignal = 0;
  final _sheetKey = GlobalKey<NotationSheetViewState>();

  Future<void> _openRulerGridMenu(
    TimelineRangeSelection area,
    Offset position,
  ) async {
    final controller = ref.read(editorControllerProvider.notifier);
    final groups = controller.selectedInputGrids;
    final result = await showTupletMenu(
      context,
      position,
      actual: groups.firstOrNull?.group.actualCount ?? 3,
      normal: groups.firstOrNull?.group.normalCount ?? 2,
      hasGroup: groups.isNotEmpty,
    );
    if (result == null || !mounted) return;
    final error = controller.setRulerInputGrid(
      actual: result.actual,
      normal: result.normal,
      remove: result.action == 'remove',
    );
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
    }
  }

  Future<void> _openStickingAssignment(String measureId) async {
    final snapshot = ref
        .read(editorControllerProvider)
        .copyWith(selectedMeasureId: measureId);
    if (StickingAssignment(snapshot, measureId: measureId).targets.isEmpty) {
      return;
    }
    await ref.read(playbackProvider.notifier).stop();
    if (!mounted) return;
    final draft = await showStickingAssignmentDialog(context, snapshot);
    if (!mounted || draft == null) return;
    if (!ref
        .read(editorControllerProvider.notifier)
        .applyStickingAssignments(draft)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Selected notes changed. Reopen Sticking to edit the current selection.',
          ),
        ),
      );
    }
  }

  void _handleArrow({int horizontal = 0, int vertical = 0, bool swap = false}) {
    if (_keyboardIsInTextField) return;
    final editor = ref.read(editorControllerProvider.notifier);
    if (!_sheetView) {
      if (!swap) {
        if (horizontal != 0) {
          editor.moveSelectedNote(horizontal);
        } else {
          editor.moveSelectedNoteRow(vertical);
        }
      }
      return;
    }
    final id = ref.read(editorControllerProvider).selectedMeasureId;
    final target = _sheetKey.currentState?.adjacentMeasure(
      id,
      horizontal: horizontal,
      vertical: vertical,
    );
    if (target == null) return;
    if (swap) {
      editor.swapMeasures(id, target);
    } else {
      editor.selectMeasures(target);
      editor.clearGridInsertionCursor();
    }
  }

  void _zoomSheet(int steps) {
    if (!_paginatedSheet) {
      final controller = ref.read(editorControllerProvider.notifier);
      final previous = ref.read(editorControllerProvider).zoomPercent;
      controller.setZoomPercent(previous + steps * 10);
      final next = ref.read(editorControllerProvider).zoomPercent;
      if (next != previous) _showZoomIndicator(next);
      return;
    }
    final stepSize =
        _pageZoomPercent > 200 || (_pageZoomPercent == 200 && steps > 0)
        ? 25
        : 10;
    final next = (_pageZoomPercent + steps * stepSize).clamp(
      SheetPageLayout.minZoomPercent,
      SheetPageLayout.maxZoomPercent,
    );
    if (next == _pageZoomPercent) return;
    _pageZoomPercent = next;
    _showZoomIndicator(next);
  }

  void _showZoomIndicator(int percent) {
    _zoomIndicatorTimer?.cancel();
    setState(() => _zoomIndicatorPercent = percent);
    _zoomIndicatorTimer = Timer(const Duration(milliseconds: 850), () {
      if (mounted) setState(() => _zoomIndicatorPercent = null);
    });
  }

  bool get _keyboardIsInTextField {
    if (ModalRoute.of(context)?.isCurrent == false) return true;
    final BuildContext? focusContext =
        FocusManager.instance.primaryFocus?.context;
    return focusContext?.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  Future<void> _openStructureMeasure(String measureId) async {
    await ref.read(playbackProvider.notifier).stop();
    if (!mounted ||
        ref.read(editorControllerProvider).pattern.indexOfMeasure(measureId) <
            0) {
      return;
    }
    ref.read(editorControllerProvider.notifier).selectMeasure(measureId);
    setState(() {
      _focusedMeasureId = measureId;
      _staffEditMode = true;
    });
  }

  void _navigateFocusedMeasure(int delta) {
    if (!_staffEditMode ||
        _focusedMeasureId == null ||
        _keyboardIsInTextField) {
      return;
    }
    final EditorState current = ref.read(editorControllerProvider);
    final int index = current.pattern.indexOfMeasure(_focusedMeasureId!);
    final int target = index + delta;
    if (index < 0 || target < 0 || target >= current.pattern.measureCount) {
      return;
    }
    final String measureId = current.pattern.measures[target].id;
    ref.read(editorControllerProvider.notifier).selectMeasure(measureId);
    setState(() => _focusedMeasureId = measureId);
  }

  Future<void> _deleteSheetMeasures() async {
    final EditorState current = ref.read(editorControllerProvider);
    if (current.selectedNotes.isNotEmpty || current.selection != null) {
      ref.read(editorControllerProvider.notifier).removeSelectedNote();
      return;
    }
    final List<Measure> targets = current.pattern.measures
        .where(
          (Measure measure) => current.selectedMeasureIds.contains(measure.id),
        )
        .toList(growable: false);
    if (targets.isEmpty || current.pattern.measureCount <= 1) return;
    final int noteCount = targets.fold<int>(
      0,
      (int count, Measure measure) => count + measure.notes.length,
    );
    if (noteCount > 0) {
      final bool confirmed = await showAppConfirmation(
        context: context,
        title: targets.length == 1
            ? 'Delete measure ${current.pattern.indexOfMeasure(targets.single.id) + 1}?'
            : 'Delete ${targets.length} measures?',
        description:
            'This will remove $noteCount notes. The entire operation can be undone.',
        confirmLabel: 'Delete measures',
        destructive: true,
      );
      if (!mounted || !confirmed) return;
    }
    ref.read(editorControllerProvider.notifier).deleteSelectedMeasures();
  }

  @override
  void dispose() {
    _zoomIndicatorTimer?.cancel();
    super.dispose();
  }

  Future<void> _openTool(WidgetBuilder builder) async {
    if (_toolRouteOpen) return;
    _toolRouteOpen = true;
    // The toolbar click can unlock the studio clock before the first Play.
    unawaited(
      WebAudioEngine.unlockFromUserGesture().catchError((Object _) {
        // Play can retry and report an activation failure.
      }),
    );
    try {
      await ref.read(playbackProvider.notifier).stop();
      if (!mounted) return;

      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      final route = PageRouteBuilder<void>(
        fullscreenDialog: true,
        allowSnapshotting: false,
        transitionDuration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 220),
        reverseTransitionDuration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 180),
        pageBuilder: (context, _, _) =>
            RepaintBoundary(child: Builder(builder: builder)),
        transitionsBuilder: (context, animation, _, child) {
          if (reduceMotion) return child;
          return SlideTransition(
            position: animation
                .drive(CurveTween(curve: Curves.easeOutCubic))
                .drive(Tween(begin: const Offset(1, 0), end: Offset.zero)),
            textDirection: Directionality.of(context),
            child: child,
          );
        },
      );
      await Navigator.of(context, rootNavigator: true).push<void>(route);
      // push completes when the pop is requested. Keep blocking duplicate
      // opens until the outgoing transition and overlay removal finish.
      await route.completed;
    } finally {
      _toolRouteOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final WidgetRef ref = this.ref;
    final EditorState state = ref.watch(editorControllerProvider);
    final EditorController controller = ref.read(
      editorControllerProvider.notifier,
    );
    final StudioPalette palette = context.studio;
    final String? playbackScopeId = _staffEditMode ? _focusedMeasureId : null;
    final Set<NoteSelection> selectedNoteRefs = <NoteSelection>{
      ...state.selectedNotes,
      if (state.selection != null) state.selection!,
    };
    final List<DrumNote> selectedNotes = <DrumNote>[
      for (final NoteSelection target in selectedNoteRefs)
        if (state.pattern.measureById(target.measureId)?.noteById(target.noteId)
            case final DrumNote note)
          note,
    ];
    final List<DrumNote> rollEligibleNotes = selectedNotes
        .where(
          (DrumNote note) =>
              <InstrumentFamily>{
                InstrumentFamily.snare,
                InstrumentFamily.tom,
              }.contains(DrumKit.requireById(note.instrumentId).family) &&
              note.durationTicks >= 80,
        )
        .toList(growable: false);
    final DrumNote? firstRollNote = rollEligibleNotes.firstOrNull;

    Future<void> saveProject() async {
      try {
        await ref.read(savingProjectProvider.notifier).save();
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
              'in measure $measureNumber and following measures that inherit its meter. '
              'They will be removed. The change can be undone.',
          confirmLabel: 'Change meter',
          destructive: true,
        );
        if (!confirmed) return;
      }
      if (!context.mounted) return;
      controller.setSelectedTimeSignature(signature);
    }

    Future<void> openNoteActions(
      String measureId,
      DrumNote? note,
      Offset globalPosition,
    ) async {
      final DrumInstrument? instrument = note == null
          ? null
          : DrumKit.byId(note.instrumentId);
      if (note == null || instrument == null) return;
      final NoteSelection target = NoteSelection(
        measureId: measureId,
        noteId: note.id,
      );
      final EditorState currentState = ref.read(editorControllerProvider);
      final bool noteIsSelected =
          currentState.selection == target ||
          currentState.selectedNotes.contains(target);
      if (!noteIsSelected) {
        controller.selectNote(measureId: measureId, noteId: note.id);
      }
      final NoteMenuAction? action = await showNoteContextMenu(
        context: context,
        globalPosition: globalPosition,
        note: note,
        instrument: instrument,
        hasRoll: note.roll != null,
      );
      if (action == null) return;
      if (!context.mounted) return;
      switch (action) {
        case NoteMenuAction.assignSticking:
          await _openStickingAssignment(measureId);
        case NoteMenuAction.normal:
          controller.setArticulation(NoteArticulation.normal);
        case NoteMenuAction.accent:
          controller.setArticulation(NoteArticulation.accent);
        case NoteMenuAction.ghost:
          controller.setArticulation(NoteArticulation.ghost);
        case NoteMenuAction.open:
          controller.setArticulation(NoteArticulation.open);
        case NoteMenuAction.footSplash:
          controller.setArticulation(NoteArticulation.footSplash);
        case NoteMenuAction.clearTechnique:
          controller.setTechnique(DrumTechnique.standard);
        case NoteMenuAction.sideStick:
          controller.setTechnique(DrumTechnique.sideStick);
        case NoteMenuAction.rimshot:
          controller.setTechnique(DrumTechnique.rimshot);
        case NoteMenuAction.halfOpen:
          controller.setTechnique(DrumTechnique.halfOpen);
        case NoteMenuAction.techniqueOpen:
          controller.setTechnique(DrumTechnique.open);
        case NoteMenuAction.pedal:
          controller.setTechnique(DrumTechnique.pedal);
        case NoteMenuAction.bell:
          controller.setTechnique(DrumTechnique.bell);
        case NoteMenuAction.choked:
          controller.setTechnique(DrumTechnique.choked);
        case NoteMenuAction.doubleRoll:
          controller.setRollSpec(
            RollSpec(
              kind: RollKind.doubleStroke,
              strokeCount: _rollStrokeCount(note.durationTicks, 120),
            ),
          );
        case NoteMenuAction.clearRoll:
          controller.setRollSpec(null);
        case NoteMenuAction.flam:
          controller.setGraceGroup(GraceGroupKind.flam, techniqueOnly: true);
        case NoteMenuAction.clearGraceGroup:
          final graceError = controller.clearSelectedGrace(techniqueOnly: true);
          if (graceError != null && mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(graceError)));
          }
        case NoteMenuAction.stickingRight:
          controller.setSticking(StickingHand.right);
        case NoteMenuAction.stickingLeft:
          controller.setSticking(StickingHand.left);
        case NoteMenuAction.clearSticking:
          controller.setSticking(null);
        case NoteMenuAction.delete:
          controller.removeNote(measureId: measureId, noteId: note.id);
      }
    }

    Future<void> openNoteMenu(NotationCell cell, Offset position) =>
        openNoteActions(cell.measure.id, cell.existingNote, position);

    Future<void> editNotation(String measureId) async {
      final measure = ref
          .read(editorControllerProvider)
          .pattern
          .measureById(measureId);
      if (measure == null) return;
      final settings = await showNotationSettings(context, measure);
      if (settings != null && context.mounted) {
        controller.setMeasureNotation(measureId, settings);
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
        onNotation: () => editNotation(measureId),
        onSelected: (signature) {
          unawaited(requestTimeSignature(measureId, signature));
        },
      );
    }

    Future<void> openSheetMeasureMenu(
      String measureId,
      Offset globalPosition,
    ) async {
      final EditorState currentState = ref.read(editorControllerProvider);
      final int measureIndex = currentState.pattern.indexOfMeasure(measureId);
      if (measureIndex < 0) return;
      final measure = currentState.pattern.measures[measureIndex];
      final Set<String> targetIds =
          currentState.selectedMeasureIds.contains(measureId)
          ? currentState.selectedMeasureIds
          : <String>{measureId};
      final SheetMeasureAction? action = await showSheetMeasureContextMenu(
        context: context,
        globalPosition: globalPosition,
        canDelete: currentState.pattern.measureCount > 1,
        currentSection: measure.sectionName,
        selectedMeasureCount: targetIds.length,
        canAssignSticking: measure.notes.isNotEmpty,
      );
      if (!context.mounted || action == null) return;
      final EditorController editor = ref.read(
        editorControllerProvider.notifier,
      );
      switch (action.type) {
        case SheetMeasureActionType.sticking:
          await _openStickingAssignment(measureId);
        case SheetMeasureActionType.notation:
          await editNotation(measureId);
        case SheetMeasureActionType.addAfter:
          editor.addMeasureAfter(measureId);
        case SheetMeasureActionType.delete:
          final Set<String> deletableIds =
              targetIds.length >= currentState.pattern.measureCount
              ? targetIds.difference(<String>{
                  currentState.pattern.measures.last.id,
                })
              : targetIds;
          final List<Measure> targets = currentState.pattern.measures
              .where((Measure item) => deletableIds.contains(item.id))
              .toList(growable: false);
          final int noteCount =
              targets.fold<int>(
                0,
                (int count, Measure item) => count + item.notes.length,
              ) +
              currentState.pattern.variations.fold<int>(
                0,
                (int count, variation) =>
                    count +
                    variation.notesByMeasureId.entries
                        .where((entry) => deletableIds.contains(entry.key))
                        .fold<int>(
                          0,
                          (int sum, entry) => sum + entry.value.length,
                        ),
              );
          if (noteCount > 0) {
            final bool confirmed = await showAppConfirmation(
              context: context,
              title: targets.length == 1
                  ? 'Delete measure ${currentState.pattern.indexOfMeasure(targets.single.id) + 1}?'
                  : 'Delete ${targets.length} measures?',
              description:
                  'This will remove $noteCount notes. The entire operation can be undone.',
              confirmLabel: 'Delete measure',
              destructive: true,
            );
            if (!context.mounted || !confirmed) return;
          }
          if (!currentState.selectedMeasureIds.contains(measureId)) {
            editor.selectMeasures(measureId);
          }
          editor.deleteSelectedMeasures();
        case SheetMeasureActionType.setSection:
          editor.setMeasuresSection(targetIds, action.sectionName);
        case SheetMeasureActionType.duplicateSection:
          editor.duplicateSection(measureId);
        case SheetMeasureActionType.clearSection:
          editor.setMeasuresSection(targetIds, null);
      }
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
            tabs.openProject(pattern, newBlank: true);
          } else {
            controller.openPattern(pattern);
          }
      }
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
                ref
                    .read(playbackProvider.notifier)
                    .toggle(measureScopeId: playbackScopeId);
              },
              const SingleActivator(LogicalKeyboardKey.pageUp): () =>
                  _navigateFocusedMeasure(-1),
              const SingleActivator(LogicalKeyboardKey.pageDown): () =>
                  _navigateFocusedMeasure(1),
              const SingleActivator(
                LogicalKeyboardKey.keyD,
                control: true,
              ): () {
                if (_sheetView && !_keyboardIsInTextField) {
                  controller.addMeasureAfterSelection();
                }
              },
              const SingleActivator(LogicalKeyboardKey.keyD, meta: true): () {
                if (_sheetView && !_keyboardIsInTextField) {
                  controller.addMeasureAfterSelection();
                }
              },
              const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                  _handleArrow(horizontal: -1),
              const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                  _handleArrow(horizontal: 1),
              const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                  _handleArrow(vertical: -1),
              const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                  _handleArrow(vertical: 1),
              if (_sheetView) ...{
                const SingleActivator(
                  LogicalKeyboardKey.arrowLeft,
                  shift: true,
                ): () =>
                    _handleArrow(horizontal: -1, swap: true),
                const SingleActivator(
                  LogicalKeyboardKey.arrowRight,
                  shift: true,
                ): () =>
                    _handleArrow(horizontal: 1, swap: true),
                const SingleActivator(
                  LogicalKeyboardKey.arrowUp,
                  shift: true,
                ): () =>
                    _handleArrow(vertical: -1, swap: true),
                const SingleActivator(
                  LogicalKeyboardKey.arrowDown,
                  shift: true,
                ): () =>
                    _handleArrow(vertical: 1, swap: true),
              },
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
                if (_sheetView) {
                  unawaited(_deleteSheetMeasures());
                } else {
                  controller.removeSelectedNote();
                }
              },
              const SingleActivator(LogicalKeyboardKey.backspace): () {
                if (_sheetView) {
                  unawaited(_deleteSheetMeasures());
                } else {
                  controller.removeSelectedNote();
                }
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
                    onOpenMetronome: () =>
                        ProjectTabsScope.maybeOf(context)?.openStudioTool !=
                            null
                        ? ProjectTabsScope.maybeOf(context)!
                              .openStudioTool!(StudioTool.metronome)
                        : unawaited(
                            _openTool(
                              (_) => const ProviderScope(
                                child: StandaloneMetronomeScreen(),
                              ),
                            ),
                          ),
                    onOpenRhythmDictation: () =>
                        ProjectTabsScope.maybeOf(context)?.openStudioTool !=
                            null
                        ? ProjectTabsScope.maybeOf(context)!
                              .openStudioTool!(StudioTool.rhythmTrainer)
                        : unawaited(
                            _openTool(
                              (_) => const ProviderScope(
                                child: RhythmDictationScreen(),
                              ),
                            ),
                          ),
                    onOpenPractice: () =>
                        ProjectTabsScope.maybeOf(context)?.openStudioTool !=
                            null
                        ? ProjectTabsScope.maybeOf(context)!
                              .openStudioTool!(StudioTool.practice)
                        : unawaited(
                            _openTool(
                              (_) => PracticeScreen(source: state.pattern),
                            ),
                          ),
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
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: context.isCompact ? AppSpacing.md : 28,
                      vertical: 6,
                    ),
                    child: EditorScoreHeader(
                      state: state,
                      tempoDisplayValue: state.tempoControlValue,
                      playbackMeasureScopeId: playbackScopeId,
                      onTempoChanged: (int bpm) {
                        if (playbackScopeId == null &&
                            (state.selectionRange != null ||
                                (state.selectedMeasureIndex == 0 &&
                                    state.pattern.tempoRegions.isEmpty))) {
                          controller.setTempo(bpm);
                        } else {
                          controller.setTempoForMeasure(
                            state.selectedMeasureId,
                            bpm,
                          );
                        }
                      },
                      onVoicingChanged: controller.setVoicing,
                      onVariationChanged: controller.switchVariation,
                      onVariationCreate: controller.createVariation,
                      onVariationCreateFromSelection:
                          controller.createVariationFromSelection,
                      onVariationRename: controller.renameVariation,
                      onVariationDelete: controller.deleteVariation,
                      selectedCount: selectedNoteRefs.length,
                      sheetView: _sheetView,
                      paginatedSheet: _paginatedSheet,
                      editingPageLayout: _editingPageLayout,
                      onTogglePageLayoutEditor: () => setState(
                        () => _editingPageLayout = !_editingPageLayout,
                      ),
                      onPaginatedSheetChanged: (value) =>
                          setState(() => _paginatedSheet = value),
                      onSheetViewChanged: (bool sheet) {
                        if (_sheetView == sheet) return;
                        setState(() {
                          _sheetView = sheet;
                          if (sheet) {
                            _staffEditMode = false;
                          } else {
                            _focusedMeasureId = state.selectedMeasureId;
                            _staffEditMode = true;
                          }
                        });
                        if (sheet) controller.clearGridInsertionCursor();
                      },
                      zoomIndicatorPercent: _zoomIndicatorPercent,
                    ),
                  ),
                  Expanded(
                    child: _ScoreAndGrid(
                      sheetKey: _sheetKey,
                      active: widget.active,
                      pattern: state.scorePattern,
                      zoom: state.zoom,
                      paginatedSheet: _paginatedSheet,
                      pageZoom: _pageZoomPercent / 100,
                      editingPageLayout: _editingPageLayout,
                      onZoomStep: _zoomSheet,
                      selectedMeasureId: state.selectedMeasureId,
                      focusedMeasureId: _focusedMeasureId,
                      stickingMode: false,
                      onNoteContext: (target, position) => openNoteActions(
                        target.measureId,
                        ref
                            .read(editorControllerProvider)
                            .pattern
                            .measureById(target.measureId)
                            ?.noteById(target.noteId),
                        position,
                      ),
                      sheetView: _sheetView,
                      onSheetMeasureContext: openSheetMeasureMenu,
                      onMeasureSelected:
                          (
                            String measureId, {
                            bool extend = false,
                            bool toggle = false,
                            bool preserveRange = false,
                          }) {
                            controller.selectMeasures(
                              measureId,
                              extend: extend,
                              toggle: toggle,
                              preserveRangeSelection:
                                  preserveRange &&
                                  ref
                                          .read(editorControllerProvider)
                                          .loopRange !=
                                      null,
                            );
                            if (!preserveRange) {
                              controller.clearGridInsertionCursor();
                            }
                          },
                      onEditMeasure: (String measureId) {
                        controller.selectMeasure(
                          measureId,
                          preserveRangeSelection: true,
                        );
                        controller.clearGridInsertionCursor();
                        setState(() {
                          _focusedMeasureId = measureId;
                          _sheetView = false;
                          _staffEditMode = true;
                        });
                      },
                      onClearSelection: () {
                        controller.clearSelection();
                        controller.clearMeasureSelection();
                        controller.clearGridInsertionCursor();
                      },
                      grid: EditorWorkspace(
                        state: state,
                        structureDock: !_sheetView && _staffEditMode
                            ? EditorStructureSidebar(
                                focusedMeasureId:
                                    _focusedMeasureId ??
                                    state.selectedMeasureId,
                                onNavigate: _openStructureMeasure,
                              )
                            : null,
                        stickingMode: false,
                        toolsDock: !_sheetView && _staffEditMode
                            ? NotationToolsDock(
                                selectedCount: selectedNoteRefs.length,
                                durationTicks:
                                    controller.selectedWrittenDuration,
                                restSelected: state.placementIsRest,
                                rollEnabled: rollEligibleNotes.isNotEmpty,
                                stemControlsEnabled:
                                    state.voicing == StaffVoicing.linear,
                                selectedStemDirection:
                                    selectedNotes.isNotEmpty &&
                                        selectedNotes
                                                .map(
                                                  (n) =>
                                                      n.linearStemDirection ??
                                                      n.stemDirection,
                                                )
                                                .toSet()
                                                .length ==
                                            1
                                    ? selectedNotes.first.linearStemDirection ??
                                          selectedNotes.first.stemDirection
                                    : null,
                                accentSelected: selectedNotes.any(
                                  (note) =>
                                      note.articulation ==
                                      NoteArticulation.accent,
                                ),
                                strongAccentSelected: selectedNotes.any(
                                  (note) =>
                                      note.articulation ==
                                          NoteArticulation.accent &&
                                      note.velocity >= 127,
                                ),
                                ghostSelected: selectedNotes.any(
                                  (note) =>
                                      note.articulation ==
                                      NoteArticulation.ghost,
                                ),
                                crescendoSelected: selectedNotes.any(
                                  (note) =>
                                      note.dynamicMark == DynamicMark.crescendo,
                                ),
                                diminuendoSelected: selectedNotes.any(
                                  (note) =>
                                      note.dynamicMark ==
                                      DynamicMark.diminuendo,
                                ),
                                graceEnabled:
                                    controller.canCreateGraceFromSelection,
                                graceSelected: selectedNotes.any(
                                  (note) =>
                                      note.graceGroup?.kind ==
                                      GraceGroupKind.flam,
                                ),
                                dragSelected: selectedNotes.any(
                                  (note) =>
                                      note.graceGroup?.kind ==
                                      GraceGroupKind.drag,
                                ),
                                onDrag: () {
                                  if (!controller.canCreateGraceFromSelection) {
                                    return;
                                  }
                                  final error = controller
                                      .createGraceFromSelection(
                                        GraceGroupKind.drag,
                                      );
                                  if (error != null) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(error)),
                                    );
                                  }
                                },
                                onDuration: controller.setPlacementDuration,
                                onTriplet: () {
                                  final error = controller
                                      .makeSelectedTriplets();
                                  if (error != null) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(error)),
                                    );
                                  }
                                },
                                onTie: () {
                                  final error = controller.toggleSelectedTies();
                                  if (error != null) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(error)),
                                    );
                                  }
                                },
                                tieSelected: selectedNotes.any(
                                  (n) => n.tieToNext,
                                ),
                                onTripletFeel: () async {
                                  final feel = await showTripletFeel(
                                    context,
                                    RhythmicPerformance(state.pattern)
                                        .feelAtMeasure(
                                          state.pattern.indexOfMeasure(
                                            state.selectedMeasure.id,
                                          ),
                                        ),
                                  );
                                  if (feel != null && mounted) {
                                    controller.setTripletFeel(feel);
                                  }
                                },
                                onToggleDot: controller.togglePlacementDot,
                                canSetDuration:
                                    controller.canSetPlacementDuration,
                                onRest: () => controller.setPlacementRest(
                                  !state.placementIsRest,
                                ),
                                onArticulation: controller.setArticulation,
                                onStrongAccent: controller.setSelectedMarcato,
                                onDynamic: (bool crescendo) =>
                                    controller.applySelectedDynamicContour(
                                      crescendo: crescendo,
                                    ),
                                onBeam: controller.setBeamDirective,
                                onResetDurations: (all) =>
                                    controller.useAutomaticNoteDurations(
                                      entireProject: all,
                                    ),
                                onGrace: (bool enabled) {
                                  if (enabled &&
                                      !controller.canCreateGraceFromSelection) {
                                    return;
                                  }
                                  final error = enabled
                                      ? controller.createGraceFromSelection(
                                          GraceGroupKind.flam,
                                        )
                                      : controller.clearSelectedGrace();
                                  if (error != null) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(error)),
                                    );
                                  }
                                },
                                onRoll: (bool enabled) {
                                  if (!enabled) {
                                    controller.setRollSpec(null);
                                    return;
                                  }
                                  if (firstRollNote == null) return;
                                  controller.setRollSpec(
                                    RollSpec(
                                      kind: RollKind.doubleStroke,
                                      strokeCount: _rollStrokeCount(
                                        firstRollNote.durationTicks,
                                        120,
                                      ),
                                    ),
                                  );
                                },
                                onStemDirection:
                                    controller.setSelectedStemDirection,
                              )
                            : null,
                        wheelInputEnabled: widget.active && !_sheetView,
                        resetZoomSignal: _resetGridZoomSignal,
                        onGridZoomChanged: _showZoomIndicator,
                        focusedMeasureId: _focusedMeasureId,
                        onMeasureTap: (measureId) {
                          controller.selectMeasure(
                            measureId,
                            preserveRangeSelection:
                                ref
                                    .read(editorControllerProvider)
                                    .selectedMeasureId !=
                                measureId,
                          );
                          if (!_sheetView) {
                            setState(() {
                              _focusedMeasureId = measureId;
                              _staffEditMode = true;
                            });
                          }
                        },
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
                            exactPosition: cell.musicalPosition,
                          );
                        },
                        onRulerContext: _openRulerGridMenu,
                        onCellContext: openNoteMenu,
                      ),
                      onMeasureTimeRequest: openMeasureMenu,
                    ),
                  ),
                  EditorSelectionBar(
                    onGridChanged: controller.setGrid,
                    onGridModeChanged: controller.setGridMode,
                    sheetView: _sheetView,
                    onNavigateToSection: (String measureId) {
                      if (ref
                              .read(editorControllerProvider)
                              .selectedMeasureId ==
                          measureId) {
                        _sheetKey.currentState?.revealMeasure(measureId);
                      }
                      controller.selectMeasure(measureId);
                      controller.clearGridInsertionCursor();
                    },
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
    required this.sheetKey,
    required this.active,
    required this.pattern,
    required this.zoom,
    required this.onZoomStep,
    required this.paginatedSheet,
    required this.pageZoom,
    required this.editingPageLayout,
    required this.selectedMeasureId,
    required this.focusedMeasureId,
    required this.sheetView,
    required this.onSheetMeasureContext,
    required this.onMeasureSelected,
    required this.onEditMeasure,
    required this.grid,
    required this.onMeasureTimeRequest,
    required this.onClearSelection,
    required this.stickingMode,
    required this.onNoteContext,
  });
  final DrumPattern pattern;
  final GlobalKey<NotationSheetViewState> sheetKey;
  final bool active;
  final double zoom;
  final ValueChanged<int> onZoomStep;
  final bool paginatedSheet;
  final double pageZoom;
  final bool editingPageLayout;
  final String selectedMeasureId;
  final String? focusedMeasureId;
  final bool sheetView;
  final void Function(String measureId, Offset globalPosition)
  onSheetMeasureContext;
  final void Function(
    String measureId, {
    bool extend,
    bool toggle,
    bool preserveRange,
  })
  onMeasureSelected;
  final ValueChanged<String> onEditMeasure;
  final Widget grid;
  final VoidCallback onClearSelection;
  final bool stickingMode;
  final void Function(NoteSelection, Offset) onNoteContext;
  final void Function(String measureId, Offset globalPosition)
  onMeasureTimeRequest;
  @override
  State<_ScoreAndGrid> createState() => _ScoreAndGridState();
}

class _ScoreAndGridState extends State<_ScoreAndGrid> {
  // Reserve a small engraving gutter below the staff so low notation marks
  // (such as crescendo hairpins and tuplet brackets) stay above the grid.
  double get _scorePanelHeight => StaffPainter.heightFor(widget.pattern) + 14;
  final _sheetPageSettings = <String, SheetPageSettings>{};
  bool _gridCollapsed = false;
  bool _sequencerOpened = false;
  bool _collapseHandleHovered = false;
  bool _collapseHandleFocused = false;

  Widget _scorePanel({required double staffVerticalOffset}) => SizedBox(
    width: double.infinity,
    height: _scorePanelHeight,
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
                active: widget.active && !widget.sheetView,
                focusedMeasureId: widget.focusedMeasureId,
                stickingMode: widget.stickingMode,
                onNoteContext: widget.onNoteContext,
                showTempoMarks: false,
                onMeasureTimeRequest: widget.onMeasureTimeRequest,
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _bothPanels(double availableHeight) {
    // Offstage still lays out its child. Mount the sequencer on first use,
    // then retain its scroll and focus state for subsequent mode changes.
    if (!widget.sheetView) _sequencerOpened = true;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        if (_sequencerOpened)
          Offstage(
            offstage: widget.sheetView,
            child: ExcludeFocus(
              excluding: widget.sheetView,
              child: TickerMode(
                enabled: !widget.sheetView,
                child: _sequencerPanels(availableHeight),
              ),
            ),
          ),
        if (widget.sheetView)
          Positioned.fill(
            child: NotationSheetView(
              key: widget.sheetKey,
              active: widget.active,
              pattern: widget.pattern,
              zoom: widget.zoom,
              onZoomStep: widget.onZoomStep,
              paginated: widget.paginatedSheet,
              pageZoom: widget.pageZoom,
              pageSettings: _sheetPageSettings.putIfAbsent(
                widget.pattern.id,
                SheetPageSettings.new,
              ),
              editingPageLayout: widget.editingPageLayout,
              selectedMeasureId: widget.selectedMeasureId,
              onMeasureSelected: widget.onMeasureSelected,
              onClearSelection: widget.onClearSelection,
              onEditMeasure: widget.onEditMeasure,
              onMeasureContext: widget.onSheetMeasureContext,
            ),
          ),
      ],
    );
  }

  Widget _sequencerPanels(double availableHeight) {
    const Duration duration = Duration(milliseconds: 320);
    const Curve curve = Curves.easeInOutCubic;
    final double gridHeight = (availableHeight - _scorePanelHeight)
        .clamp(280, 1200)
        .toDouble();
    final double contentHeight = availableHeight < _scorePanelHeight + 280
        ? _scorePanelHeight + 280
        : availableHeight;
    final double centeredScoreTop = ((availableHeight - _scorePanelHeight) / 2)
        .clamp(0, double.infinity)
        .toDouble();
    final double scoreTop = _gridCollapsed ? centeredScoreTop : 0;
    final bool compact =
        MediaQuery.sizeOf(context).width < AppBreakpoints.compact;
    final double gridTopInset = compact ? AppSpacing.sm : AppSpacing.md;
    final double staffTargetCenterY = _gridCollapsed
        ? StaffPainter.heightFor(widget.pattern) / 2
        : (StaffPainter.heightFor(widget.pattern) + gridTopInset) / 2 - 2;
    final double staffVerticalOffset =
        staffTargetCenterY -
        (StaffPainter.staffCenterY +
            StaffPainter.paddingFor(widget.pattern) * StaffPainter.scale);
    final double handleLeftInset = _gridCollapsed
        ? (compact ? AppSpacing.sm + 8 : 30)
        : (compact ? AppSpacing.sm + 2 : 22);
    final double handleTop = _gridCollapsed
        ? availableHeight - 36
        : _scorePanelHeight + gridTopInset;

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
              height: _scorePanelHeight,
              child: _scorePanel(staffVerticalOffset: staffVerticalOffset),
            ),
            AnimatedPositioned(
              duration: duration,
              curve: curve,
              top: _gridCollapsed ? contentHeight : _scorePanelHeight,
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
    final bool visible =
        _gridCollapsed || _collapseHandleHovered || _collapseHandleFocused;
    return MouseRegion(
      onEnter: (_) => setState(() => _collapseHandleHovered = true),
      onExit: (_) => setState(() => _collapseHandleHovered = false),
      child: Semantics(
        button: true,
        label: _gridCollapsed
            ? 'Expand step sequencer'
            : 'Collapse step sequencer',
        child: InkWell(
          onFocusChange: (focused) =>
              setState(() => _collapseHandleFocused = focused),
          splashFactory: NoSplash.splashFactory,
          borderRadius: BorderRadius.circular(8),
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
            child: AnimatedOpacity(
              opacity: visible ? 1 : 0,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 120),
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
