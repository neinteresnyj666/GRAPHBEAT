import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/utilities/id_factory.dart';
import '../../editor/data/initial_pattern.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/presentation/controllers/editor_controller.dart';
import '../../editor/presentation/screens/editor_screen.dart';
import '../../playback/presentation/playback_controller.dart';
import 'project_actions.dart';
import 'project_tab_scope.dart';

final class ProjectTabSession {
  const ProjectTabSession({
    required this.id,
    required this.container,
    required this.focusNode,
  });

  final String id;
  final ProviderContainer container;
  final FocusNode focusNode;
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
        final ProjectTabSession tab = _createSession(
          initial,
          savedPattern: saved,
        );
        setState(() {
          _tabs.add(tab);
          _activeTabId = tab.id;
        });
        tab.focusNode.requestFocus();
      });
    }
  }

  ProjectTabSession _createSession(
    DrumPattern pattern, {
    DrumPattern? savedPattern,
  }) {
    final ProviderContainer container = ProviderContainer(
      parent: _parent,
      overrides: [
        editorControllerProvider.overrideWith(EditorController.new),
        playbackProvider.overrideWith(PlaybackController.new),
        savedPatternProvider.overrideWith(SavedPattern.new),
      ],
    );
    container.read(editorControllerProvider.notifier).openPattern(pattern);
    if (savedPattern != null) {
      container.read(savedPatternProvider.notifier).mark(savedPattern);
    }
    return ProjectTabSession(
      id: IdFactory.next('tab'),
      container: container,
      focusNode: FocusNode(debugLabel: 'Project editor tab'),
    );
  }

  void _openProject(DrumPattern pattern, {bool markSaved = false}) {
    final ProjectTabSession tab = _createSession(
      pattern,
      savedPattern: markSaved ? pattern : null,
    );
    final ProjectTabSession? active = _activeTab;
    if (active != null) {
      active.container.read(playbackProvider.notifier).stop();
    }
    setState(() {
      _tabs.add(tab);
      _activeTabId = tab.id;
    });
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

  Future<void> _closeTab(ProjectTabSession tab) async {
    final DrumPattern pattern = tab.container
        .read(editorControllerProvider)
        .pattern;
    final DrumPattern? saved = tab.container.read(savedPatternProvider);
    if (saved != pattern) {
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
    tab.container.read(playbackProvider.notifier).stop();
    final bool wasActive = tab.id == _activeTabId;
    final int oldIndex = _tabs.indexWhere((item) => item.id == tab.id);
    setState(() {
      _tabs.remove(tab);
      if (_tabs.isEmpty) {
        final ProjectTabSession replacement = _createSession(
          createEmptyPattern('Untitled groove'),
        );
        _tabs.add(replacement);
        _activeTabId = replacement.id;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) replacement.focusNode.requestFocus();
        });
      } else if (wasActive) {
        final int nextIndex = oldIndex.clamp(0, _tabs.length - 1);
        _activeTabId = _tabs[nextIndex].id;
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      tab.container.dispose();
      tab.focusNode.dispose();
    });
  }

  @override
  void dispose() {
    for (final ProjectTabSession tab in _tabs) {
      tab.container.dispose();
      tab.focusNode.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ProjectTabSession? active = _activeTab;
    if (active == null) return const SizedBox.shrink();
    return IndexedStack(
      index: _tabs.indexWhere((tab) => tab.id == active.id),
      children: <Widget>[
        for (final ProjectTabSession tab in _tabs)
          ExcludeFocus(
            excluding: tab.id != active.id,
            child: TickerMode(
              enabled: tab.id == active.id,
              child: UncontrolledProviderScope(
                container: tab.container,
                child: ProjectTabsScope(
                  openProject: _openProject,
                  child: EditorScreen(
                    focusNode: tab.focusNode,
                    tabsBar: ProjectTabsBar(
                      tabs: List<ProjectTabSession>.unmodifiable(_tabs),
                      activeTabId: active.id,
                      onSelect: _selectTab,
                      onClose: _closeTab,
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

final class ProjectTabsBar extends ConsumerWidget {
  const ProjectTabsBar({
    super.key,
    required this.tabs,
    required this.activeTabId,
    required this.onSelect,
    required this.onClose,
  });

  final List<ProjectTabSession> tabs;
  final String activeTabId;
  final ValueChanged<String> onSelect;
  final ValueChanged<ProjectTabSession> onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final StudioPalette palette = context.studio;
    final activeState = ref.watch(editorControllerProvider);
    final DrumPattern? activeSavedPattern = ref.watch(savedPatternProvider);
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: palette.background.withValues(alpha: .72),
        border: Border(
          bottom: BorderSide(color: palette.border.withValues(alpha: .7)),
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  for (var index = 0; index < tabs.length; index++) ...<Widget>[
                    if (index > 0)
                      ExcludeSemantics(
                        child: Container(
                          width: 1,
                          height: 18,
                          margin: const EdgeInsets.symmetric(horizontal: 7),
                          color: palette.borderStrong.withValues(alpha: .72),
                        ),
                      ),
                    _ProjectTabButton(
                      tab: tabs[index],
                      active: tabs[index].id == activeTabId,
                      currentPattern: tabs[index].id == activeTabId
                          ? activeState.pattern
                          : tabs[index].container
                                .read(editorControllerProvider)
                                .pattern,
                      currentSaved: tabs[index].id == activeTabId
                          ? activeSavedPattern
                          : tabs[index].container.read(savedPatternProvider),
                      onSelect: () => onSelect(tabs[index].id),
                      onClose: () => onClose(tabs[index]),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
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
