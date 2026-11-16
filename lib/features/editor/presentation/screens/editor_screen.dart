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
import '../widgets/help_dialog.dart';
import '../widgets/note_context_menu.dart';
import '../widgets/measure_time_menu.dart';
import '../widgets/measure_context_menu.dart';
import '../widgets/project_name_dialog.dart';
import '../widgets/instrument_mixer_dialog.dart';
import '../../data/initial_pattern.dart';
import '../../../projects/presentation/project_tab_scope.dart';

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
  int _gridZoomPercent = 100;
  int? _zoomIndicatorPercent;
  Timer? _zoomIndicatorTimer;
  final int _resetGridZoomSignal = 0;
  final GlobalKey _groupingPaletteKey = GlobalKey(
    debugLabel: 'note-grouping-palette',
  );

  void _zoomSheet(int steps) {
    if (!_paginatedSheet) {
      final controller = ref.read(editorControllerProvider.notifier);
      controller.setZoomPercent(
        ref.read(editorControllerProvider).zoomPercent + steps * 10,
      );
      _showZoomIndicator(ref.read(editorControllerProvider).zoomPercent);
      return;
    }
    setState(() {
      final stepSize =
          _pageZoomPercent > 200 || (_pageZoomPercent == 200 && steps > 0)
          ? 25
          : 10;
      _pageZoomPercent = (_pageZoomPercent + steps * stepSize).clamp(
        SheetPageLayout.minZoomPercent,
        SheetPageLayout.maxZoomPercent,
      );
      _zoomIndicatorPercent = _pageZoomPercent;
    });
    _zoomIndicatorTimer?.cancel();
    _zoomIndicatorTimer = Timer(const Duration(milliseconds: 850), () {
      if (mounted) setState(() => _zoomIndicatorPercent = null);
    });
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
    int? focusedMeasureTempo;
    if (playbackScopeId != null) {
      final int focusedIndex = state.pattern.indexOfMeasure(playbackScopeId);
      if (focusedIndex >= 0) {
        final int focusedStart = state.pattern.measures
            .take(focusedIndex)
            .fold<int>(0, (int total, measure) => total + measure.lengthTicks);
        focusedMeasureTempo = state.pattern.tempoAtTick(focusedStart);
      }
    }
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
    final DrumNote? firstSelectedNote = selectedNotes.firstOrNull;
    final int selectedRollStrokeCount = firstSelectedNote == null
        ? 2
        : _rollStrokeCount(firstSelectedNote.durationTicks, 120);
    final int rollEligibleCount = selectedNotes.where((DrumNote note) {
      final InstrumentFamily family = DrumKit.requireById(note.instrumentId)
          .family;
      return (family == InstrumentFamily.snare ||
              family == InstrumentFamily.tom) &&
          note.durationTicks >= selectedRollStrokeCount * 40;
    }).length;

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
      final NoteMenuAction? action = await showNoteContextMenu(
        context: context,
        globalPosition: globalPosition,
        note: note,
        instrument: instrument,
        hasTeacherComment: note.teacherComment != null,
        hasRoll: note.roll != null,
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
          controller.setGraceGroup(GraceGroupKind.flam);
        case NoteMenuAction.clearGraceGroup:
          controller.setGraceGroup(null);
        case NoteMenuAction.stickingRight:
          controller.setSticking(StickingHand.right);
        case NoteMenuAction.stickingLeft:
          controller.setSticking(StickingHand.left);
        case NoteMenuAction.clearSticking:
          controller.setSticking(null);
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

    Future<void> openSheetMeasureMenu(
      String measureId,
      Offset globalPosition,
    ) async {
      final EditorState currentState = ref.read(editorControllerProvider);
      final int measureIndex = currentState.pattern.indexOfMeasure(measureId);
      if (measureIndex < 0) return;
      final measure = currentState.pattern.measures[measureIndex];
      final SheetMeasureAction? action = await showSheetMeasureContextMenu(
        context: context,
        globalPosition: globalPosition,
        canDelete: currentState.pattern.measureCount > 1,
        currentSection: measure.sectionName,
        hasTeacherNote: measure.teacherNote != null,
      );
      if (!context.mounted || action == null) return;
      final EditorController editor = ref.read(
        editorControllerProvider.notifier,
      );
      switch (action.type) {
        case SheetMeasureActionType.addAfter:
          editor.addMeasureAfter(measureId);
        case SheetMeasureActionType.delete:
          if (measure.notes.isNotEmpty) {
            final bool confirmed = await showAppConfirmation(
              context: context,
              title: 'Delete measure ${measureIndex + 1}?',
              description: 'This measure contains notes. Deleting it will remove them from the project. You can undo this action.',
              confirmLabel: 'Delete measure',
              destructive: true,
            );
            if (!context.mounted || !confirmed) return;
          }
          editor.deleteMeasure(measureId);
        case SheetMeasureActionType.setSection:
          editor.setMeasureSection(measureId, action.sectionName);
        case SheetMeasureActionType.duplicateSection:
          editor.duplicateSection(measureId);
        case SheetMeasureActionType.clearSection:
          editor.setMeasureSection(measureId, null);
        case SheetMeasureActionType.teacherNote:
          final TextEditingController input = TextEditingController(
            text: measure.teacherNote ?? '',
          );
          final String? note = await showDialog<String>(
            context: context,
            builder: (BuildContext dialogContext) => AlertDialog(
              title: Text(
                measure.teacherNote == null
                    ? 'Add teacher note'
                    : 'Edit teacher note',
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
                    hintText: 'Note for this measure',
                  ),
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                if (measure.teacherNote != null)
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
          if (note != null && context.mounted) {
            editor.setMeasureTeacherNote(measureId, note);
          }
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
            tabs.openProject(pattern);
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
                if (_sheetView) controller.addMeasureAfterSelection();
              },
              const SingleActivator(LogicalKeyboardKey.keyD, meta: true): () {
                if (_sheetView) controller.addMeasureAfterSelection();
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
                    onOpenMetronome: () => unawaited(
                      _openTool(
                        (_) => const ProviderScope(
                          child: StandaloneMetronomeScreen(),
                        ),
                      ),
                    ),
                    onOpenRhythmDictation: () => unawaited(
                      _openTool(
                        (_) =>
                            const ProviderScope(child: RhythmDictationScreen()),
                      ),
                    ),
                    onOpenPractice: () => unawaited(
                      _openTool((_) => PracticeScreen(source: state.pattern)),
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
                      tempoDisplayValue: focusedMeasureTempo,
                      playbackMeasureScopeId: playbackScopeId,
                      onTempoChanged: (int bpm) {
                        final String? measureId = playbackScopeId;
                        if (measureId == null) {
                          controller.setTempo(bpm);
                        } else {
                          controller.setTempoForMeasure(measureId, bpm);
                        }
                      },
                      onVoicingChanged: controller.setVoicing,
                      onVariationChanged: controller.switchVariation,
                      onVariationCreate: controller.createVariation,
                      onVariationCreateFromSelection:
                          controller.createVariationFromSelection,
                      onVariationRename: controller.renameVariation,
                      onVariationDelete: controller.deleteVariation,
                      staffEditing: _staffEditMode,
                      sheetView: _sheetView,
                      paginatedSheet: _paginatedSheet,
                      pageZoomPercent: _pageZoomPercent,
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
                      groupingPaletteKey: _groupingPaletteKey,
                      selectedCount: selectedNoteRefs.length,
                      rollEligibleCount: rollEligibleCount,
                      onGroupingDirective: controller.setBeamDirective,
                      onRollChanged: (bool enabled) {
                        if (!enabled) {
                          controller.setRollSpec(null);
                          return;
                        }
                        if (firstSelectedNote == null) return;
                        controller.setRollSpec(
                          RollSpec(
                            kind: RollKind.doubleStroke,
                            strokeCount: _rollStrokeCount(
                              firstSelectedNote.durationTicks,
                              120,
                            ),
                          ),
                        );
                      },
                      onGraceChanged: (bool enabled) => controller
                          .setGraceGroup(enabled ? GraceGroupKind.flam : null),
                      onStickingChanged: controller.setSticking,

                      gridZoomPercent: _sheetView ? 100 : _gridZoomPercent,
                      zoomIndicatorPercent: _zoomIndicatorPercent,
                    ),
                  ),
                  Expanded(
                    child: _ScoreAndGrid(
                      active: widget.active,
                      pattern: state.scorePattern,
                      zoom: state.zoom,
                      paginatedSheet: _paginatedSheet,
                      pageZoom: _pageZoomPercent / 100,
                      editingPageLayout: _editingPageLayout,
                      onZoomStep: _zoomSheet,
                      selectedMeasureId: state.selectedMeasureId,
                      focusedMeasureId: _focusedMeasureId,
                      sheetView: _sheetView,
                      onSheetMeasureContext: openSheetMeasureMenu,
                      onMeasureSelected:
                          (
                            String measureId, {
                            bool extend = false,
                            bool toggle = false,
                          }) {
                            controller.selectMeasures(
                              measureId,
                              extend: extend,
                              toggle: toggle,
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
                        wheelInputEnabled: widget.active && !_sheetView,
                        resetZoomSignal: _resetGridZoomSignal,
                        onGridZoomChanged: (percent) {
                          setState(() => _gridZoomPercent = percent);
                          _showZoomIndicator(state.zoomPercent);
                        },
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
                          );
                        },
                        onCellContext: openNoteMenu,
                      ),
                      onMeasureTimeRequest: openMeasureMenu,
                      groupingPaletteKey: _groupingPaletteKey,
                    ),
                  ),
                  EditorSelectionBar(
                    onGridChanged: controller.setGrid,
                    onGridModeChanged: controller.setGridMode,
                    sheetView: _sheetView,
                    onNavigateToSection: (String measureId) {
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
    required this.groupingPaletteKey,
  });
  final DrumPattern pattern;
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
  final void Function(String measureId, {bool extend, bool toggle})
  onMeasureSelected;
  final ValueChanged<String> onEditMeasure;
  final Widget grid;
  final VoidCallback onClearSelection;
  final GlobalKey groupingPaletteKey;
  final void Function(String measureId, Offset globalPosition)
  onMeasureTimeRequest;
  @override
  State<_ScoreAndGrid> createState() => _ScoreAndGridState();
}

class _ScoreAndGridState extends State<_ScoreAndGrid> {
  final _sheetPageSettings = <String, SheetPageSettings>{};
  bool _gridCollapsed = false;
  bool _sequencerOpened = false;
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
                active: widget.active && !widget.sheetView,
                focusedMeasureId: widget.focusedMeasureId,
                showTempoMarks: false,
                onMeasureTimeRequest: widget.onMeasureTimeRequest,
                groupingPaletteKey: widget.groupingPaletteKey,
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
