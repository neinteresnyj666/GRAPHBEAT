import '../../learning/presentation/learning_center.dart';
import '../../learning/presentation/learning_lab.dart';
import '../../learning/domain/learning_catalog.dart';
import '../../../app/widgets/studio_edge_dock.dart';
import '../../rudiments/presentation/rudiments_screen.dart';
import '../../../app/widgets/studio_mode_transition.dart';
import '../../../app/studio_navigation.dart';
import '../../home/presentation/home_dashboard.dart';
import '../../home/presentation/studio_settings_dialog.dart';
import '../../home/data/recent_projects.dart';
import '../../playback/data/web_audio_engine.dart';
import '../../playback/presentation/standalone_metronome_controller.dart';
import '../../playback/presentation/standalone_metronome_screen.dart';
import '../../rhythm_dictation/presentation/rhythm_dictation_controller.dart';
import '../../rhythm_dictation/presentation/rhythm_dictation_screen.dart';
import '../../practice/presentation/practice_screen.dart';
import '../../editor/presentation/widgets/instrument_mixer_dialog.dart';
import '../data/project_templates.dart';
import '../../../core/widgets/app_dialog.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/widgets/studio_backdrop.dart';
import '../../../core/utilities/id_factory.dart';
import '../../../core/widgets/horizontal_drag_scroll.dart';
import '../../../core/widgets/app_button.dart';
import '../../editor/data/initial_pattern.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/presentation/controllers/editor_controller.dart';
import '../../editor/presentation/controllers/editor_state.dart';
import '../../editor/presentation/screens/editor_screen.dart';
import '../../playback/presentation/playback_controller.dart';
import '../data/session_draft.dart';
import '../data/pattern_codec.dart';
import 'project_actions.dart';
import 'project_tab_scope.dart';

final class ProjectTabSession {
  ProjectTabSession({
    required this.id,
    required this.container,
    required this.focusNode,
    this.blankPattern,
  });

  final String id;
  final ProviderContainer container;
  final FocusNode focusNode;
  final DrumPattern? blankPattern;
  late final ProviderSubscription<DrumPattern> edits;
  late final ProviderSubscription<DrumPattern?> saves;
  String? draftId;
  Timer? draftTimer;

  void dispose() {
    draftTimer?.cancel();
    edits.close();
    saves.close();
    container.dispose();
    focusNode.dispose();
  }
}

/// Hosts independent editor and transport provider containers inside one
/// browser app surface. The local project database remains shared by parents.
final class ProjectTabsHost extends ConsumerStatefulWidget {
  const ProjectTabsHost({super.key});

  @override
  ConsumerState<ProjectTabsHost> createState() => _ProjectTabsHostState();
}

final class _ProjectTabsHostState extends ConsumerState<ProjectTabsHost> {
  final List<ProjectTabSession> _tabs = <ProjectTabSession>[];
  ProviderContainer? _parent;
  String? _activeTabId;
  bool _initialTabScheduled = false;
  bool _reportedDraftStorageError = false;
  bool _editorOpened = false;
  final Set<StudioSurface> _openedTools = {};
  final Map<StudioSurface, StudioSurface> _toolReturnSurface = {};
  final Map<StudioSurface, FocusScopeNode> _toolFocus = {};
  DrumPattern? _practiceSource;
  bool _switching = false;
  bool _lessonOpen = false;
  bool _practiceAfterOpen = false;
  final _homeActions = ProjectActionController();
  final _drafts = SessionDrafts();
  late final _exit = _drafts.onPageExit(_flushDrafts);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _parent ??= ProviderScope.containerOf(context, listen: false);
    if (_tabs.isEmpty && !_initialTabScheduled) {
      _initialTabScheduled = true;
      final DrumPattern initial = ref.read(editorControllerProvider).pattern;
      final DrumPattern? saved = ref.read(savedPatternProvider);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final restored = _drafts.read();
        final revision = ref.read(savedPatternProvider.notifier).revision;
        final sessions = [
          if ((restored.isEmpty &&
                  ref.read(studioNavigationProvider) == StudioSurface.editor) ||
              (saved != null && !restored.any((d) => d.pattern.id == saved.id)))
            _createSession(initial, savedPattern: saved, revision: revision),
          for (final draft in restored)
            _createSession(
              draft.pattern,
              revision: draft.revision,
              newBlank: draft.pattern.name == 'Untitled',
            )..draftId = draft.pattern.id,
        ];
        if (sessions.isEmpty) return;
        final tab = sessions.last;
        setState(() {
          _tabs.addAll(sessions);
          _activeTabId = tab.id;
        });
        _updateExitGuard();
        if (ref.read(studioNavigationProvider) == StudioSurface.editor) {
          tab.focusNode.requestFocus();
        }
      });
    }
  }

  ProjectTabSession _createSession(
    DrumPattern pattern, {
    DrumPattern? savedPattern,
    int? revision,
    bool newBlank = false,
  }) {
    final sharedPlaybackPreferences = _parent!.read(
      playbackPreferencesProvider,
    );
    final ProviderContainer container = ProviderContainer(
      parent: _parent,
      overrides: [
        editorControllerProvider.overrideWith(EditorController.new),
        playbackProvider.overrideWith(PlaybackController.new),
        playbackPreferencesProvider.overrideWithValue(
          sharedPlaybackPreferences,
        ),
        savedPatternProvider.overrideWith(SavedPattern.new),
        savingProjectProvider.overrideWith(ProjectSave.new),
      ],
    );
    container.read(editorControllerProvider.notifier).openPattern(pattern);
    final marker = container.read(savedPatternProvider.notifier);
    if (savedPattern != null && revision != null) {
      marker.mark(savedPattern, revision);
    } else {
      marker.restoreRevision(revision);
    }
    final tab = ProjectTabSession(
      id: IdFactory.next('tab'),
      container: container,
      focusNode: FocusNode(debugLabel: 'Project editor tab'),
      blankPattern: newBlank ? pattern : null,
    );
    tab.edits = container.listen(
      editorControllerProvider.select((state) => state.pattern),
      (previous, next) {
        tab.draftTimer?.cancel();
        tab.draftTimer = Timer(
          const Duration(milliseconds: 280),
          () => _writeDraft(tab),
        );
        _updateExitGuard();
      },
    );
    tab.saves = container.listen(savedPatternProvider, (_, _) {
      _writeDraft(tab);
      if (mounted) ref.invalidate(homeProjectsProvider);
    });
    return tab;
  }

  bool _dirty(ProjectTabSession tab) {
    final current = tab.container.read(editorControllerProvider).pattern;
    final saved = tab.container.read(savedPatternProvider);
    if (saved != null) return current != saved;
    final blank = tab.blankPattern;
    if (blank == null) return true;
    if (identical(current, blank)) return false;
    return current.id != blank.id ||
        current.name != blank.name ||
        current.measureCount != blank.measureCount ||
        current.instrumentSamples.isNotEmpty ||
        current.totalNotes != 0 ||
        PatternCodec.encode(current, pretty: false) !=
            PatternCodec.encode(blank, pretty: false);
  }

  void _forgetSavedProject(String id) {
    for (final tab in _tabs) {
      if (tab.container.read(editorControllerProvider).pattern.id == id) {
        tab.container.read(savedPatternProvider.notifier).clearSavedCopy();
        _writeDraft(tab);
      }
    }
    _updateExitGuard();
  }

  void _updateExitGuard() => _exit.guard(
    _tabs.any(
      (tab) => _dirty(tab) && (tab.draftId != null || tab.draftTimer != null),
    ),
  );

  void _writeDraft(ProjectTabSession tab) {
    tab.draftTimer?.cancel();
    tab.draftTimer = null;
    final pattern = tab.container.read(editorControllerProvider).pattern;
    final previousId = tab.draftId;
    tab.draftId = _dirty(tab) ? pattern.id : null;
    try {
      if (previousId != null && previousId != tab.draftId) {
        _drafts.remove(previousId);
      }
      if (tab.draftId != null) {
        _drafts.write((
          pattern: pattern,
          revision: tab.container.read(savedPatternProvider.notifier).revision,
        ));
      } else {
        _drafts.remove(pattern.id);
      }
    } on Object {
      if (!_reportedDraftStorageError && mounted) {
        _reportedDraftStorageError = true;
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text(
              'Draft recovery is unavailable. Save or export before leaving.',
            ),
          ),
        );
      }
    }
    _updateExitGuard();
  }

  void _flushDrafts() {
    for (final tab in _tabs) {
      if (tab.draftId != null || tab.draftTimer != null) _writeDraft(tab);
    }
  }

  void _openProject(
    DrumPattern pattern, {
    int? revision,
    TimelineRangeSelection? loopRange,
    bool newBlank = false,
  }) {
    ref.read(recentProjectsProvider.notifier).opened(pattern.id);
    ref.read(studioNavigationProvider.notifier).editor();
    if (_practiceAfterOpen) {
      _practiceAfterOpen = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openStudioTool(StudioTool.practice);
      });
    }
    for (final tab in _tabs) {
      if (tab.container.read(editorControllerProvider).pattern.id ==
          pattern.id) {
        _selectTab(tab.id);
        return;
      }
    }
    final ProjectTabSession tab = _createSession(
      pattern,
      savedPattern: revision == null ? null : pattern,
      revision: revision,
      newBlank: newBlank,
    );
    if (loopRange != null) {
      tab.container
          .read(editorControllerProvider.notifier)
          .selectNotes(
            const <NoteSelection>[],
            origin: SelectionOrigin.grid,
            range: loopRange,
            loopRange: loopRange,
          );
    }
    final ProjectTabSession? active = _activeTab;
    if (active != null) {
      active.container.read(playbackProvider.notifier).stop();
    }
    setState(() {
      _tabs.add(tab);
      _activeTabId = tab.id;
    });
    if (revision == null) _writeDraft(tab);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) tab.focusNode.requestFocus();
    });
  }

  ProjectTabSession? get _activeTab {
    for (final ProjectTabSession tab in _tabs) {
      if (tab.id == _activeTabId) return tab;
    }
    return null;
  }

  void _selectTab(String id) {
    ref.read(studioNavigationProvider.notifier).editor();
    final tab = _tabs.where((t) => t.id == id).firstOrNull;
    if (tab != null) {
      ref
          .read(recentProjectsProvider.notifier)
          .opened(tab.container.read(editorControllerProvider).pattern.id);
    }
    if (id == _activeTabId) return;
    _activeTab?.container.read(playbackProvider.notifier).stop();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _activeTabId = id);
    for (final ProjectTabSession tab in _tabs) {
      if (tab.id == id) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) tab.focusNode.requestFocus();
        });
        break;
      }
    }
  }

  void _newBlankProject() =>
      _openProject(createEmptyPattern('Untitled'), newBlank: true);

  void _reorderTab(String sourceId, String targetId, bool after) {
    final source = _tabs.indexWhere((tab) => tab.id == sourceId);
    final target = _tabs.indexWhere((tab) => tab.id == targetId);
    if (source < 0 || target < 0 || source == target) return;
    final destination = target + (after ? 1 : 0) - (source < target ? 1 : 0);
    if (source == destination) return;
    setState(() => _tabs.insert(destination, _tabs.removeAt(source)));
  }

  Future<void> _closeTab(ProjectTabSession tab) async {
    if (!_tabs.contains(tab) || tab.container.read(savingProjectProvider)) {
      return;
    }
    final DrumPattern pattern = tab.container
        .read(editorControllerProvider)
        .pattern;
    final bool isEmptyUntitledTab =
        tab.blankPattern != null && pattern.totalNotes == 0;
    if (_dirty(tab) && !isEmptyUntitledTab) {
      final bool discard =
          await showDialog<bool>(
            context: context,
            builder: (BuildContext context) => AlertDialog(
              title: const Text('Close project tab?'),
              content: Text(
                '“${pattern.name}” has unsaved changes. Close this tab and discard them?',
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Discard and close'),
                ),
              ],
            ),
          ) ??
          false;
      if (!discard || !mounted) return;
    }
    if (!_tabs.contains(tab) || tab.container.read(savingProjectProvider)) {
      return;
    }
    tab.container.read(playbackProvider.notifier).stop();
    final bool wasActive = tab.id == _activeTabId;
    final int oldIndex = _tabs.indexWhere((item) => item.id == tab.id);
    setState(() {
      _tabs.remove(tab);
      if (_tabs.isEmpty) {
        _activeTabId = null;
      } else if (wasActive) {
        final int nextIndex = oldIndex.clamp(0, _tabs.length - 1);
        _activeTabId = _tabs[nextIndex].id;
      }
    });
    tab.draftTimer?.cancel();
    try {
      _drafts.remove(tab.draftId ?? pattern.id);
    } on Object {
      // Storage may be disabled by browser policy.
    }
    _updateExitGuard();
    final next = _activeTab;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      tab.dispose();
      if (mounted && wasActive && identical(_activeTab, next)) {
        next?.focusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    for (final node in _toolFocus.values) {
      node.dispose();
    }
    _exit.dispose();
    for (final ProjectTabSession tab in _tabs) {
      tab.dispose();
    }
    super.dispose();
  }

  Future<void> _stopStudio() async {
    for (final tab in _tabs) {
      await tab.container.read(playbackProvider.notifier).stop();
    }
    if (_parent!.exists(standaloneMetronomeProvider)) {
      _parent!.read(standaloneMetronomeProvider.notifier).stop();
    }
    if (_parent!.exists(rhythmDictationProvider)) {
      _parent!.read(rhythmDictationProvider.notifier).stop();
    }
  }

  void _resumeEditor() {
    if (_tabs.isEmpty) {
      _newBlankProject();
    } else {
      _selectTab(_activeTabId ?? _tabs.last.id);
    }
    ref.read(studioNavigationProvider.notifier).editor();
  }

  Future<void> _openSaved(String id) async {
    try {
      final loaded = await ref.read(projectRepositoryProvider).loadRevision(id);
      if (mounted) _openProject(loaded.pattern, revision: loaded.revision);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open project: $error')),
        );
      }
    }
  }

  Future<void> _deleteSaved(String id) async {
    final yes = await showAppConfirmation(
      context: context,
      title: 'Delete saved project?',
      description: 'This removes the saved copy from your local library. Open editor tabs remain available.',
      confirmLabel: 'Delete project',
      destructive: true,
    );
    if (!yes || !mounted) return;
    try {
      await ref.read(projectRepositoryProvider).remove(id);
      if (!mounted) return;
      _forgetSavedProject(id);
      ref.invalidate(homeProjectsProvider);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete project: $error')),
        );
      }
    }
  }

  Future<void> _showTemplates() async {
    final result = await showDialog<ProjectTemplate>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Project Templates'),
        content: SizedBox(
          width: 450,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final t in ProjectTemplate.values)
                ListTile(
                  leading: Icon(
                    t == ProjectTemplate.blank
                        ? Icons.note_add_outlined
                        : Icons.library_music_outlined,
                  ),
                  title: Text(projectTemplateLabel(t)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(context, t),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    _openProject(
      createProjectFromTemplate(
        result == ProjectTemplate.blank
            ? 'Untitled'
            : projectTemplateLabel(result),
        result,
      ),
      newBlank: result == ProjectTemplate.blank,
    );
  }

  Future<void> _settings() async {
    await _stopStudio();
    if (!mounted) return;
    await showStudioSettings(
      context,
      onMixer: _activeTab == null
          ? null
          : () {
              final tab = _activeTab!;
              showInstrumentMixer(
                context,
                state: tab.container.read(editorControllerProvider),
                controller: tab.container.read(
                  editorControllerProvider.notifier,
                ),
              );
            },
    );
  }

  Future<void> _startLesson(String id) async {
    if (_lessonOpen) return;
    final LearningCatalog catalog =
        ref.read(learningCatalogProvider).asData?.value ??
        (await ref.read(learningCatalogProvider.future));

    final lesson = catalog.lessons.where((l) => l.id == id).firstOrNull;
    if (!mounted || lesson == null || _lessonOpen) return;

    setState(() => _lessonOpen = true);
    try {
      await _stopStudio();
      if (!mounted) return;
      await Navigator.of(context).push(
        studioModeRoute<void>(
          context: context,
          builder: (_) => LearningLab(lesson: lesson),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _lessonOpen = false);
        ref.invalidate(homeProjectsProvider);
      }
    }
  }

  Future<void> _openRudiments() => _switchSurface(StudioSurface.rudiments);

  Future<void> _openStudioTool(StudioTool tool) =>
      _switchSurface(switch (tool) {
        StudioTool.metronome => StudioSurface.metronome,
        StudioTool.rhythmTrainer => StudioSurface.rhythmTrainer,
        StudioTool.practice => StudioSurface.practice,
      });

  Future<void> _switchSurface(StudioSurface target) async {
    if (_switching || ref.read(studioNavigationProvider) == target) return;
    if (target == StudioSurface.practice && _activeTab == null) {
      _practiceAfterOpen = true;
      try {
        await _homeActions.execute('open');
      } finally {
        _practiceAfterOpen = false;
      }
      return;
    }
    _switching = true;
    unawaited(WebAudioEngine.unlockFromUserGesture().catchError((Object _) {}));
    try {
      await _stopStudio();
      if (!mounted) return;
      FocusManager.instance.primaryFocus?.unfocus();
      if (target == StudioSurface.editor) {
        _resumeEditor();
      } else {
        final previous = ref.read(studioNavigationProvider);
        if (target != StudioSurface.home) {
          _toolReturnSurface[target] =
              previous == StudioSurface.home || previous == StudioSurface.editor
              ? previous
              : (_toolReturnSurface[previous] ?? StudioSurface.home);
        }
        if (target == StudioSurface.practice) {
          _practiceSource = _activeTab!.container
              .read(editorControllerProvider)
              .pattern;
        }
        if (target != StudioSurface.home) {
          setState(() => _openedTools.add(target));
        }
        ref.read(studioNavigationProvider.notifier).open(target);
      }
    } finally {
      _switching = false;
    }
  }

  Widget _toolSurface(StudioSurface tool, StudioSurface current) {
    final active = tool == current && !_lessonOpen;
    void back() =>
        _switchSurface(_toolReturnSurface[tool] ?? StudioSurface.home);
    final child = switch (tool) {
      StudioSurface.metronome => StandaloneMetronomeScreen(
        active: active,
        onBack: back,
        onSettings: _settings,
      ),
      StudioSurface.rhythmTrainer => RhythmDictationScreen(
        active: active,
        onBack: back,
      ),
      StudioSurface.practice => PracticeScreen(
        key: ObjectKey(_practiceSource),
        source: _practiceSource!,
        active: active,
        onBack: back,
      ),
      StudioSurface.rudiments => RudimentsScreen(
        active: active,
        onHome: () => _switchSurface(StudioSurface.home),
        onOpenCopy: _openProject,
      ),
      _ => const SizedBox.shrink(),
    };
    return Positioned.fill(
      key: ValueKey('tool-slot-${tool.name}'),
      child: StudioSurfaceTransition(
        visible: active,
        animateFirstShow: true,
        child: FocusScope(
          node: _toolFocus.putIfAbsent(tool, () => FocusScopeNode()),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = ref.watch(studioNavigationProvider);
    ref.listen(studioNavigationProvider, (previous, next) {
      if (previous != next) {
        FocusManager.instance.primaryFocus?.unfocus();
        unawaited(_stopStudio());
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ref.read(studioNavigationProvider) == next) {
          _toolFocus[next]?.requestFocus();
        }
      });
      if (next == StudioSurface.home) {
        _flushDrafts();
        ref.invalidate(homeProjectsProvider);
      }
    });
    if (surface == StudioSurface.editor) _editorOpened = true;
    return ProjectTabsScope(
      openProject: _openProject,
      onProjectRemoved: _forgetSavedProject,
      openStudioTool: _openStudioTool,
      startLesson: _startLesson,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.f1): () =>
              showLearningCenter(
                context,
                onStartLesson: _startLesson,
                topic: switch (surface) {
                  StudioSurface.home => 'orientation',
                  StudioSurface.editor => 'editor',
                  StudioSurface.metronome => 'metronome',
                  StudioSurface.rhythmTrainer => 'trainer',
                  StudioSurface.practice => 'practice',
                  StudioSurface.rudiments => 'rudiments',
                },
              ),
        },
        child: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              if (_editorOpened)
                Positioned.fill(
                  key: const ValueKey('editor-mode-slot'),
                  child: StudioSurfaceTransition(
                    key: const ValueKey('editor-mode-surface'),
                    visible: surface == StudioSurface.editor && !_lessonOpen,
                    animateFirstShow: true,
                    child: _workspace(context),
                  ),
                ),
              Positioned.fill(
                key: const ValueKey('home-mode-slot'),
                child: StudioSurfaceTransition(
                  key: const ValueKey('home-mode-surface'),
                  visible: surface == StudioSurface.home,
                  maintainState: false,
                  child: HomeDashboard(
                    onNew: _newBlankProject,
                    onLibrary: () => _homeActions.execute('open'),
                    onImport: () => _homeActions.execute('import'),
                    onTemplates: _showTemplates,
                    onRudiments: _openRudiments,
                    onSettings: _settings,
                    onEditor: _resumeEditor,
                    onTool: _openStudioTool,
                    onOpen: _openSaved,
                    onDelete: _deleteSaved,
                  ),
                ),
              ),
              for (final tool in _openedTools) _toolSurface(tool, surface),
              if (StudioEdgeDock.isAvailableOn(surface))
                StudioEdgeDock(current: surface, onSelected: _switchSurface),
              ProjectActions(
                key: const ValueKey('home-project-actions'),
                controller: _homeActions,
                hasProject: false,
                showButton: false,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _workspace(BuildContext context) {
    final ProjectTabSession? active = _activeTab;
    if (active == null) {
      if (!_initialTabScheduled) return const SizedBox.shrink();
      return ProjectTabsScope(
        openProject: _openProject,
        onProjectRemoved: _forgetSavedProject,
        child: Scaffold(
          body: SafeArea(
            child: StudioBackdrop(
              child: Stack(
                children: [
                  const Positioned(
                    top: 14,
                    right: 20,
                    child: ProjectActions(hasProject: false),
                  ),
                  Center(
                    child: AppButton(
                      label: 'New project',
                      icon: Icons.add_rounded,
                      variant: AppButtonVariant.primary,
                      onPressed: _newBlankProject,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return IndexedStack(
      index: _tabs.indexWhere((tab) => tab.id == active.id),
      children: <Widget>[
        for (final ProjectTabSession tab in _tabs)
          ExcludeFocus(
            key: ValueKey(tab.id),
            excluding:
                tab.id != active.id ||
                ref.read(studioNavigationProvider) != StudioSurface.editor,
            child: TickerMode(
              enabled:
                  tab.id == active.id &&
                  ref.read(studioNavigationProvider) == StudioSurface.editor,
              child: UncontrolledProviderScope(
                container: tab.container,
                child: ProjectTabsScope(
                  openProject: _openProject,
                  onProjectRemoved: _forgetSavedProject,
                  openStudioTool: _openStudioTool,
                  startLesson: _startLesson,
                  child: EditorScreen(
                    active:
                        tab.id == active.id &&
                        ref.read(studioNavigationProvider) ==
                            StudioSurface.editor,
                    focusNode: tab.focusNode,
                    tabsBar: ProjectTabsBar(
                      tabs: List<ProjectTabSession>.unmodifiable(_tabs),
                      visible: tab.id == active.id,
                      activeTabId: active.id,
                      onSelect: _selectTab,
                      onClose: _closeTab,
                      onReorder: _reorderTab,
                      onCreateUntitled: _newBlankProject,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

final class ProjectTabsBar extends ConsumerStatefulWidget {
  const ProjectTabsBar({
    super.key,
    required this.tabs,
    required this.visible,
    required this.activeTabId,
    required this.onSelect,
    required this.onClose,
    required this.onReorder,
    required this.onCreateUntitled,
  });

  final List<ProjectTabSession> tabs;
  final bool visible;
  final String activeTabId;
  final ValueChanged<String> onSelect;
  final ValueChanged<ProjectTabSession> onClose;
  final void Function(String sourceId, String targetId, bool after) onReorder;
  final VoidCallback onCreateUntitled;

  @override
  ConsumerState<ProjectTabsBar> createState() => _ProjectTabsBarState();
}

final class _ProjectTabsBarState extends ConsumerState<ProjectTabsBar> {
  final ScrollController _scroll = ScrollController();
  final _dragScroll = HorizontalDragScroll();
  bool _hovered = false;
  bool _addButtonFocused = false;
  (String, bool)? _dropHint;
  String? _revealedTab;

  @override
  void dispose() {
    _dragScroll.stop();
    _scroll.dispose();
    super.dispose();
  }

  void _onPointerSignal(PointerSignalEvent event, bool overflow) {
    if (!overflow || event is! PointerScrollEvent) return;
    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    if (keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isShiftPressed ||
        keyboard.isMetaPressed) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (resolved) {
      if (resolved is! PointerScrollEvent || !_scroll.hasClients) return;
      final double delta =
          resolved.scrollDelta.dx.abs() > resolved.scrollDelta.dy.abs()
          ? resolved.scrollDelta.dx
          : resolved.scrollDelta.dy;
      if (delta == 0) return;
      _scroll.jumpTo(
        (_scroll.offset + delta).clamp(0.0, _scroll.position.maxScrollExtent),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    final activeState = ref.watch(editorControllerProvider);
    final DrumPattern? activeSavedPattern = ref.watch(savedPatternProvider);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        const double tabWidth = 190;
        const double separatorSpace = 15;
        const double addWidth = 40;
        final double tabsWidth =
            widget.tabs.length * tabWidth +
            math.max(0, widget.tabs.length - 1) * separatorSpace;
        final bool overflow = tabsWidth + addWidth > constraints.maxWidth;
        if (!widget.visible || !overflow) {
          _revealedTab = null;
        } else if (_revealedTab != widget.activeTabId) {
          final activeId = widget.activeTabId;
          _revealedTab = activeId;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted ||
                !widget.visible ||
                widget.activeTabId != activeId ||
                !_scroll.hasClients) {
              return;
            }
            final index = widget.tabs.indexWhere((tab) => tab.id == activeId);
            if (index < 0) return;
            final position = _scroll.position;
            final start = index * (tabWidth + separatorSpace);
            final end = start + tabWidth;
            if (start < position.pixels ||
                end > position.pixels + position.viewportDimension) {
              final target = start < position.pixels
                  ? start
                  : end - position.viewportDimension;
              _scroll.jumpTo(target.clamp(0.0, position.maxScrollExtent));
            }
          });
        }
        final double viewportWidth = overflow
            ? math.max(0, constraints.maxWidth - addWidth)
            : constraints.maxWidth;
        final Widget addButton = _NewProjectTabButton(
          palette: palette,
          visible: overflow || _hovered || _addButtonFocused,
          onFocusChange: (bool focused) {
            if (_addButtonFocused != focused) {
              setState(() => _addButtonFocused = focused);
            }
          },
          onPressed: widget.onCreateUntitled,
        );
        return MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: Listener(
            onPointerSignal: (event) => _onPointerSignal(event, overflow),
            child: Container(
              height: 36,
              decoration: BoxDecoration(
                color: palette.background.withValues(alpha: .72),
                border: Border(
                  bottom: BorderSide(
                    color: palette.border.withValues(alpha: .7),
                  ),
                ),
              ),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: viewportWidth,
                    child: SingleChildScrollView(
                      controller: _scroll,
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          for (
                            var index = 0;
                            index < widget.tabs.length;
                            index++
                          ) ...<Widget>[
                            if (index > 0)
                              ExcludeSemantics(
                                child: Container(
                                  width: 1,
                                  height: 18,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                  ),
                                  color: palette.borderStrong.withValues(
                                    alpha: .72,
                                  ),
                                ),
                              ),
                            _draggableTab(
                              widget.tabs[index].id,
                              palette,
                              _ProjectTabButton(
                                tab: widget.tabs[index],
                                active:
                                    widget.tabs[index].id == widget.activeTabId,
                                currentPattern:
                                    widget.tabs[index].id == widget.activeTabId
                                    ? activeState.pattern
                                    : widget.tabs[index].container
                                          .read(editorControllerProvider)
                                          .pattern,
                                currentSaved:
                                    widget.tabs[index].id == widget.activeTabId
                                    ? activeSavedPattern
                                    : widget.tabs[index].container.read(
                                        savedPatternProvider,
                                      ),
                                onSelect: () =>
                                    widget.onSelect(widget.tabs[index].id),
                                onClose: () =>
                                    widget.onClose(widget.tabs[index]),
                              ),
                            ),
                          ],
                          if (!overflow) addButton,
                        ],
                      ),
                    ),
                  ),
                  if (overflow) addButton,
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _draggableTab(String id, StudioPalette palette, Widget tab) {
    return Builder(
      key: ValueKey(id),
      builder: (context) => DragTarget<String>(
        onWillAcceptWithDetails: (details) => details.data != id,
        onMove: (details) {
          final box = context.findRenderObject()! as RenderBox;
          final after =
              box.globalToLocal(details.offset).dx >= box.size.width / 2;
          if (_dropHint != (id, after)) setState(() => _dropHint = (id, after));
        },
        onLeave: (_) {
          if (_dropHint?.$1 == id) setState(() => _dropHint = null);
        },
        onAcceptWithDetails: (details) {
          final box = context.findRenderObject()! as RenderBox;
          final position = box.globalToLocal(details.offset);
          widget.onReorder(details.data, id, position.dx >= box.size.width / 2);
          if (_dropHint != null) setState(() => _dropHint = null);
        },
        builder: (context, candidates, _) => Draggable<String>(
          data: id,
          affinity: Axis.horizontal,
          dragAnchorStrategy: pointerDragAnchorStrategy,
          maxSimultaneousDrags: 1,
          onDragUpdate: (details) =>
              _dragScroll.update(context, details.globalPosition),
          onDragEnd: (_) {
            _dragScroll.stop();
            if (mounted && _dropHint != null) setState(() => _dropHint = null);
          },
          feedback: Material(
            color: palette.surfaceElevated,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Text(
                widget.tabs
                    .firstWhere((tab) => tab.id == id)
                    .container
                    .read(editorControllerProvider)
                    .pattern
                    .name,
              ),
            ),
          ),
          childWhenDragging: Opacity(opacity: .35, child: tab),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              border: candidates.isEmpty || _dropHint?.$1 != id
                  ? null
                  : _dropHint!.$2
                  ? Border(
                      right: BorderSide(color: palette.textPrimary, width: 2),
                    )
                  : Border(
                      left: BorderSide(color: palette.textPrimary, width: 2),
                    ),
            ),
            child: tab,
          ),
        ),
      ),
    );
  }
}

class _NewProjectTabButton extends StatelessWidget {
  const _NewProjectTabButton({
    required this.palette,
    required this.visible,
    required this.onFocusChange,
    required this.onPressed,
  });

  final StudioPalette palette;
  final bool visible;
  final ValueChanged<bool> onFocusChange;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 40,
    height: 36,
    child: Focus(
      canRequestFocus: false,
      onFocusChange: onFocusChange,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 150),
        child: IgnorePointer(
          ignoring: !visible,
          child: IconButton(
            tooltip: 'New project',
            onPressed: onPressed,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add_rounded, size: 18),
            color: palette.textSecondary,
          ),
        ),
      ),
    ),
  );
}

final class _ProjectTabButton extends StatefulWidget {
  const _ProjectTabButton({
    required this.tab,
    required this.active,
    required this.currentPattern,
    required this.currentSaved,
    required this.onSelect,
    required this.onClose,
  });

  final ProjectTabSession tab;
  final bool active;
  final DrumPattern currentPattern;
  final DrumPattern? currentSaved;
  final VoidCallback onSelect;
  final VoidCallback onClose;

  @override
  State<_ProjectTabButton> createState() => _ProjectTabButtonState();
}

final class _ProjectTabButtonState extends State<_ProjectTabButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    final bool dirty = widget.currentPattern != widget.currentSaved;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onSelect,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: 190,
          height: 36,
          padding: const EdgeInsets.only(left: 11, right: 5),
          decoration: BoxDecoration(
            color: widget.active
                ? palette.surfaceInteractive.withValues(alpha: .72)
                : _hovered
                ? palette.surfaceInteractive.withValues(alpha: .30)
                : Colors.transparent,
            borderRadius: BorderRadius.zero,
            boxShadow: widget.active
                ? <BoxShadow>[
                    BoxShadow(
                      color: palette.textPrimary.withValues(alpha: .045),
                      blurRadius: 10,
                      spreadRadius: -3,
                    ),
                  ]
                : const <BoxShadow>[],
          ),
          child: Row(
            children: <Widget>[
              AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: dirty ? palette.textSecondary : palette.textPrimary,
                  shape: BoxShape.circle,
                  boxShadow: widget.active && !dirty
                      ? <BoxShadow>[
                          BoxShadow(
                            color: palette.textPrimary.withValues(alpha: .3),
                            blurRadius: 5,
                          ),
                        ]
                      : const <BoxShadow>[],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.currentPattern.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.active || _hovered
                        ? palette.textPrimary
                        : palette.textSecondary,
                    fontSize: 11,
                    fontWeight: widget.active
                        ? FontWeight.w600
                        : FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              SizedBox(
                width: 24,
                height: 24,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  tooltip: 'Close tab',
                  onPressed: widget.onClose,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: _hovered || widget.active
                        ? palette.textSecondary
                        : palette.textDisabled,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
