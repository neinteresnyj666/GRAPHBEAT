import '../../../app/studio_navigation.dart';

import 'package:flutter/widgets.dart';

import '../../editor/domain/entities/pattern.dart';
import '../../editor/presentation/controllers/editor_state.dart';

/// Gives project actions access to the in-app tab host without coupling the
/// editor toolbar to the host's widget state.
final class ProjectTabsScope extends InheritedWidget {
  const ProjectTabsScope({
    super.key,
    required this.openProject,
    this.onProjectRemoved,
    this.openStudioTool,
    this.startLesson,
    required super.child,
  });

  final void Function(
    DrumPattern pattern, {
    int? revision,
    TimelineRangeSelection? loopRange,
    bool newBlank,
  })
  openProject;

  final ValueChanged<String>? onProjectRemoved;
  final ValueChanged<StudioTool>? openStudioTool;
  final ValueChanged<String>? startLesson;

  static ProjectTabsScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ProjectTabsScope>();

  @override
  bool updateShouldNotify(ProjectTabsScope oldWidget) =>
      openProject != oldWidget.openProject ||
      startLesson != oldWidget.startLesson ||
      onProjectRemoved != oldWidget.onProjectRemoved ||
      openStudioTool != oldWidget.openStudioTool;
}
