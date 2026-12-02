import '../../../core/widgets/attached_popup_menu.dart';

import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_dialog.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_typography.dart';
import '../../editor/presentation/painters/staff_painter.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/presentation/controllers/editor_controller.dart';
import '../../editor/presentation/controllers/editor_state.dart';
import '../../playback/domain/pattern_audio.dart';
import '../../playback/domain/drum_samples.dart';
import '../../playback/data/drum_sample_bank.dart';
import '../data/project_database.dart';
import '../data/project_repository.dart';
import '../data/practice_assignment.dart';
import '../data/guitar_pro_import.dart';
import '../data/pattern_codec.dart';
import '../data/project_templates.dart';
import 'project_tab_scope.dart';
import 'score_pdf_export.dart';
import 'video_export.dart';
import 'video_export_bridge.dart';
import '../../playback/presentation/playback_controller.dart';

final projectDatabaseProvider = Provider<ProjectDatabase>((ref) {
  final db = ProjectDatabase();
  ref.onDispose(() {
    db.close();
  });
  return db;
});
final projectRepositoryProvider = Provider<ProjectRepository>(
  (ref) => LocalProjectRepository(ref.watch(projectDatabaseProvider)),
);
final savedPatternProvider = NotifierProvider<SavedPattern, DrumPattern?>(
  SavedPattern.new,
);

/// Точный успешно сохранённый snapshot для консервативного dirty indicator.
class SavedPattern extends Notifier<DrumPattern?> {
  int? revision;

  @override
  DrumPattern? build() => null;

  /// Запоминает именно успешно записанный снимок. Последующая правка остаётся dirty даже при медленном save.
  void mark(DrumPattern pattern, int savedRevision) {
    revision = savedRevision;
    state = pattern;
  }

  void restoreRevision(int? savedRevision) => revision = savedRevision;

  void clearSavedCopy() {
    revision = null;
    state = null;
  }
}

final savingProjectProvider = NotifierProvider<ProjectSave, bool>(
  ProjectSave.new,
);

class ProjectSave extends Notifier<bool> {
  @override
  bool build() => false;

  Future<void> save() async {
    if (state) return;
    final pattern = ref.read(editorControllerProvider).pattern;
    final marker = ref.read(savedPatternProvider.notifier);
    state = true;
    try {
      final revision = await ref
          .read(projectRepositoryProvider)
          .saveRevision(pattern, marker.revision);
      if (ref.mounted &&
          ref.read(editorControllerProvider).pattern.id == pattern.id) {
        marker.mark(pattern, revision);
      }
    } finally {
      if (ref.mounted) state = false;
    }
  }
}

/// Диалоги библиотеки/обмена и файловые побочные эффекты, отделённые от музыки.
class ProjectActionController {
  Future<void> Function(String)? _run;
  Future<void> execute(String action) async {
    await _run?.call(action);
  }
}

class ProjectActions extends ConsumerStatefulWidget {
  const ProjectActions({
    super.key,
    this.hasProject = true,
    this.controller,
    this.showButton = true,
    this.saveOnly = false,
  });
  final ProjectActionController? controller;
  final bool showButton;
  final bool hasProject;
  final bool saveOnly;
  @override
  ConsumerState<ProjectActions> createState() => _ProjectActionsState();
}

class _ProjectActionsState extends ConsumerState<ProjectActions> {
  bool busy = false;
  @override
  void initState() {
    super.initState();
    widget.controller?._run = (value) => run(() => action(value));
  }

  @override
  void dispose() {
    widget.controller?._run = null;
    super.dispose();
  }

  /// Защищает меню от повторного запуска операции и показывает реальную ошибку через SnackBar.
  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'), duration: const Duration(seconds: 7)),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> editProjectCollection(
    Project project,
    ProjectRepository repository,
    ValueChanged<String?> onSaved,
  ) async {
    final input = TextEditingController(text: project.collection ?? '');
    final String? next = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Project collection'),
        content: TextField(
          controller: input,
          maxLength: 40,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'For example: Jazz'),
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          if (project.collection != null)
            TextButton(
              onPressed: () => Navigator.pop(context, ''),
              child: const Text('Clear'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context, input.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    input.dispose();
    if (next == null) return;
    await repository.setCollection(project.id, next);
    onSaved(next.trim().isEmpty ? null : next.trim());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Collection saved. Reopen the library to refresh.'),
      ),
    );
  }

  Future<void> editProjectClassification(
    Project project,
    ProjectRepository repository,
    ValueChanged<String?> onStyleSaved,
    ValueChanged<int?> onDifficultySaved,
  ) async {
    final input = TextEditingController(text: project.style ?? '');
    int? difficulty = project.difficulty;
    final result = await showDialog<({String? style, int? difficulty})>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Groove details'),
          content: SizedBox(
            width: 340,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: input,
                  maxLength: 32,
                  decoration: const InputDecoration(
                    labelText: 'Style',
                    hintText: 'For example: Funk',
                  ),
                  onSubmitted: (_) => Navigator.pop(context, (
                    style: input.text.trim().isEmpty ? null : input.text.trim(),
                    difficulty: difficulty,
                  )),
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<int?>(
                  initialValue: difficulty,
                  decoration: const InputDecoration(labelText: 'Difficulty'),
                  items: const [
                    DropdownMenuItem<int?>(value: null, child: Text('Not set')),
                    DropdownMenuItem<int?>(
                      value: 1,
                      child: Text('1 · Beginner'),
                    ),
                    DropdownMenuItem<int?>(value: 2, child: Text('2 · Easy')),
                    DropdownMenuItem<int?>(
                      value: 3,
                      child: Text('3 · Intermediate'),
                    ),
                    DropdownMenuItem<int?>(
                      value: 4,
                      child: Text('4 · Advanced'),
                    ),
                    DropdownMenuItem<int?>(value: 5, child: Text('5 · Expert')),
                  ],
                  onChanged: (value) =>
                      setDialogState(() => difficulty = value),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            if (project.style != null || project.difficulty != null)
              TextButton(
                onPressed: () =>
                    Navigator.pop(context, (style: null, difficulty: null)),
                child: const Text('Clear'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context, (
                style: input.text.trim().isEmpty ? null : input.text.trim(),
                difficulty: difficulty,
              )),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    input.dispose();
    if (result == null) return;
    await repository.setLibraryMetadata(
      project.id,
      style: result.style,
      difficulty: result.difficulty,
    );
    onStyleSaved(result.style);
    onDifficultySaved(result.difficulty);
  }

  /// Разрешает смену проекта без диалога только при совпадении с последним сохранённым снимком.
  Future<bool> allowSwitch() async =>
      ProjectTabsScope.maybeOf(context) != null ||
      ref.read(savedPatternProvider) ==
          ref.read(editorControllerProvider).pattern ||
      await showAppConfirmation(
        context: context,
        title: 'Leave unsaved changes?',
        description:
            'Save this project first to keep your edits in the library.',
        confirmLabel: 'Discard changes',
        destructive: true,
      );

  Future<void> _openGuitarPro(XFile file) async {
    if (await file.length() > maxGuitarProBytes) {
      throw const FormatException('Guitar Pro file exceeds 20 MB.');
    }
    final score = await loadGuitarPro(await file.readAsBytes(), file.name);
    if (!mounted) return;
    if (score.trackNames.isEmpty) {
      throw const FormatException(
        'No drum or percussion tracks in this Guitar Pro file.',
      );
    }
    final names = score.trackNames;
    final selected = <int>{0};
    final List<int>? tracks = names.length == 1
        ? const [0]
        : await showDialog<List<int>>(
            context: context,
            builder: (context) => StatefulBuilder(
              builder: (context, update) => AlertDialog(
                title: const Text('Import Guitar Pro drums'),
                content: SizedBox(
                  width: 440,
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final (index, name) in names.indexed)
                        CheckboxListTile(
                          title: Text(name),
                          subtitle: Text('Percussion track ${index + 1}'),
                          value: selected.contains(index),
                          onChanged: (checked) => update(() {
                            if (checked == true) {
                              selected.add(index);
                            } else {
                              selected.remove(index);
                            }
                          }),
                        ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: selected.isEmpty
                        ? null
                        : () =>
                              Navigator.pop(context, selected.toList()..sort()),
                    child: const Text('Review import'),
                  ),
                ],
              ),
            ),
          );
    if (!mounted || tracks == null) return;
    final results = <DrumPattern>[];
    final warnings = <String>[];
    for (final track in tracks) {
      try {
        final imported = score.convertTrack(track);
        results.add(imported.pattern);
        if (imported.warnings.isNotEmpty) {
          if (tracks.length > 1) warnings.add('${names[track]}:');
          warnings.addAll(imported.warnings);
        }
      } on FormatException catch (error) {
        warnings.add('${names[track]}: ${error.message}');
      }
    }
    if (results.isEmpty) {
      throw FormatException(
        warnings.isEmpty
            ? 'No drum tracks could be imported.'
            : warnings.join('\n'),
      );
    }
    if (warnings.isNotEmpty) {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Review Guitar Pro import'),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'GraphBeat will open an editable copy using its drum notation and kit.',
                  ),
                  const SizedBox(height: 12),
                  for (final warning in warnings)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(warning),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Open drum tracks'),
            ),
          ],
        ),
      );
      if (!mounted || accepted != true) return;
    }
    for (final result in results) {
      openImportedProject(result);
    }
  }

  void openImportedProject(DrumPattern pattern) {
    final tabs = ProjectTabsScope.maybeOf(context);
    if (tabs != null) {
      tabs.openProject(pattern);
    } else {
      ref.read(savedPatternProvider.notifier).restoreRevision(null);
      ref.read(editorControllerProvider.notifier).openPattern(pattern);
    }
  }

  /// Возвращает непустое trimmed имя до 120 символов либо null при отмене.
  Future<String?> nameDialog(String title, String initial) async {
    final input = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: input,
          autofocus: true,
          maxLength: 120,
          decoration: const InputDecoration(labelText: 'Project name'),
          onSubmitted: (s) {
            if (s.trim().isNotEmpty) Navigator.pop(context, s.trim());
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              if (input.text.trim().isNotEmpty) {
                Navigator.pop(context, input.text.trim());
              }
            },
            child: const Text('Done'),
          ),
        ],
      ),
    );
    // The route may still animate its TextField out after the result resolves.
    Future<void>.delayed(const Duration(seconds: 1), input.dispose);
    return result;
  }

  Future<({String name, ProjectTemplate template})?> newProjectDialog() async {
    final input = TextEditingController(text: 'Untitled groove');
    ProjectTemplate selectedTemplate = ProjectTemplate.blank;
    final result = await showDialog<({String name, ProjectTemplate template})>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('New project'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: input,
                  autofocus: true,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'Project name'),
                  onSubmitted: (_) {
                    if (input.text.trim().isNotEmpty) {
                      Navigator.pop(context, (
                        name: input.text.trim(),
                        template: selectedTemplate,
                      ));
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<ProjectTemplate>(
                  initialValue: selectedTemplate,
                  decoration: const InputDecoration(labelText: 'Start from'),
                  items: [
                    for (final ProjectTemplate template
                        in ProjectTemplate.values)
                      DropdownMenuItem(
                        value: template,
                        child: Text(projectTemplateLabel(template)),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedTemplate = value);
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                if (input.text.trim().isNotEmpty) {
                  Navigator.pop(context, (
                    name: input.text.trim(),
                    template: selectedTemplate,
                  ));
                }
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    Future<void>.delayed(const Duration(seconds: 1), input.dispose);
    return result;
  }

  Future<PracticeAssignment?> assignmentDialog(DrumPattern pattern) async {
    final TextEditingController title = TextEditingController(
      text: '${pattern.name} practice',
    );
    final TextEditingController instructions = TextEditingController();
    int first = 1;
    int last = pattern.measureCount;
    final PracticeAssignment? assignment = await showDialog<PracticeAssignment>(
      context: context,
      builder: (BuildContext dialogContext) => StatefulBuilder(
        builder: (BuildContext dialogContext, StateSetter setDialogState) =>
            AlertDialog(
              title: const Text('Create practice assignment'),
              content: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    TextField(
                      controller: title,
                      autofocus: true,
                      maxLength: 120,
                      decoration: const InputDecoration(
                        labelText: 'Assignment title',
                      ),
                    ),
                    TextField(
                      controller: instructions,
                      maxLength: 2000,
                      minLines: 2,
                      maxLines: 5,
                      decoration: const InputDecoration(
                        labelText: 'Teacher instructions',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: <Widget>[
                        const Text('Measures'),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: first,
                            items: <DropdownMenuItem<int>>[
                              for (
                                int value = 1;
                                value <= pattern.measureCount;
                                value++
                              )
                                DropdownMenuItem(
                                  value: value,
                                  child: Text('$value'),
                                ),
                            ],
                            onChanged: (int? value) {
                              if (value == null) return;
                              setDialogState(() {
                                first = value;
                                if (last < first) last = first;
                              });
                            },
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Text('to'),
                        ),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: last,
                            items: <DropdownMenuItem<int>>[
                              for (
                                int value = first;
                                value <= pattern.measureCount;
                                value++
                              )
                                DropdownMenuItem(
                                  value: value,
                                  child: Text('$value'),
                                ),
                            ],
                            onChanged: (int? value) {
                              if (value != null) {
                                setDialogState(() => last = value);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    if (title.text.trim().isEmpty) return;
                    Navigator.pop(
                      dialogContext,
                      PracticeAssignment(
                        title: title.text.trim(),
                        instructions: instructions.text.trim(),
                        pattern: pattern,
                        firstMeasure: first,
                        lastMeasure: last,
                        createdAt: DateTime.now(),
                      ),
                    );
                  },
                  child: const Text('Export assignment'),
                ),
              ],
            ),
      ),
    );
    Future<void>.delayed(const Duration(seconds: 1), title.dispose);
    Future<void>.delayed(const Duration(seconds: 1), instructions.dispose);
    return assignment;
  }

  /// Запрашивает путь/скачивание через file_selector; отмена не считается ошибкой.
  Future<void> export(
    Uint8List bytes,
    String extension,
    String mime, {
    String? suggestedName,
  }) async {
    final p = ref.read(editorControllerProvider).pattern;
    final String basename = (suggestedName ?? p.name)
        .replaceAll(RegExp(r'[^\w\s-]'), '')
        .trim()
        .replaceAll(' ', '_');
    final filename = '${basename.isEmpty ? 'ostinato' : basename}.$extension';
    final location = await getSaveLocation(suggestedName: filename);
    if (location == null) return;
    await XFile.fromData(
      bytes,
      name: filename,
      mimeType: mime,
    ).saveTo(location.path);
  }

  /// Маршрутизирует команды библиотеки и экспорта. Проверяет dirty перед заменой сессии.
  Future<void> action(String value) async {
    final controller = ref.read(editorControllerProvider.notifier);
    final pattern = ref.read(editorControllerProvider).pattern;
    switch (value) {
      case 'save':
        await ref.read(savingProjectProvider.notifier).save();
      case 'new':
        if (!mounted) return;
        final creation = await newProjectDialog();
        if (creation == null || !mounted) return;
        final DrumPattern newProject = createProjectFromTemplate(
          creation.name,
          creation.template,
        );
        final ProjectTabsScope? tabs = ProjectTabsScope.maybeOf(context);
        if (tabs != null) {
          tabs.openProject(
            newProject,
            newBlank: creation.template == ProjectTemplate.blank,
          );
        } else {
          controller.openPattern(newProject);
        }
      case 'rename':
        final name = await nameDialog('Rename project', pattern.name);
        if (name != null && mounted) controller.rename(name);
      case 'open':
        if (!mounted) return;
        final repository = ref.read(projectRepositoryProvider);
        final items = (await repository.listProjects()).toList();
        final projectMeters = Map<String, Set<String>>.of(
          await repository.listProjectMeters(),
        );
        if (!mounted) return;
        var favoritesOnly = false;
        String? collectionFilter;
        String? meterFilter;
        String? styleFilter;
        int? difficultyFilter;
        var tempoFilter = '';
        var searchQuery = '';
        final TextEditingController searchController = TextEditingController();
        final collections = <String, String?>{
          for (final item in items) item.id: item.collection,
        };
        final styles = <String, String?>{
          for (final item in items) item.id: item.style,
        };
        final difficulties = <String, int?>{
          for (final item in items) item.id: item.difficulty,
        };
        final List<String> meterOptions =
            projectMeters.values
                .expand((Set<String> values) => values)
                .toSet()
                .toList()
              ..sort((String a, String b) {
                final List<int> left = a.split('/').map(int.parse).toList();
                final List<int> right = b.split('/').map(int.parse).toList();
                final int top = left.first.compareTo(right.first);
                return top != 0 ? top : left.last.compareTo(right.last);
              });
        final favorites = items
            .where((item) => item.favorite)
            .map((item) => item.id)
            .toSet();
        final id = await showDialog<String>(
          context: context,
          builder: (context) => StatefulBuilder(
            builder: (context, setDialogState) {
              final List<Project> filtered = items.where((item) {
                if (favoritesOnly && !favorites.contains(item.id)) return false;
                if (collectionFilter != null &&
                    collections[item.id] != collectionFilter) {
                  return false;
                }
                if (meterFilter != null &&
                    !(projectMeters[item.id]?.contains(meterFilter) ?? false)) {
                  return false;
                }
                if (styleFilter != null && styles[item.id] != styleFilter) {
                  return false;
                }
                if (difficultyFilter != null &&
                    difficulties[item.id] != difficultyFilter) {
                  return false;
                }
                final bool matchesTempo = switch (tempoFilter) {
                  'slow' => item.tempo <= 80,
                  'mid' => item.tempo >= 81 && item.tempo <= 110,
                  'fast' => item.tempo >= 111 && item.tempo <= 140,
                  'very-fast' => item.tempo >= 141,
                  _ => true,
                };
                if (!matchesTempo) return false;
                final String query = searchQuery.trim().toLowerCase();
                return query.isEmpty ||
                    item.name.toLowerCase().contains(query) ||
                    (collections[item.id]?.toLowerCase().contains(query) ??
                        false) ||
                    (styles[item.id]?.toLowerCase().contains(query) ?? false);
              }).toList();
              return AlertDialog(
                title: const Text('Project library'),
                content: SizedBox(
                  width: 500,
                  height: 500,
                  child: Column(
                    children: [
                      Flexible(
                        flex: 3,
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextField(
                                controller: searchController,
                                decoration: const InputDecoration(
                                  hintText:
                                      'Search projects, styles or collections',
                                  prefixIcon: Icon(Icons.search_rounded),
                                  isDense: true,
                                ),
                                onChanged: (String value) =>
                                    setDialogState(() => searchQuery = value),
                              ),
                              const SizedBox(height: 16),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Wrap(
                                  spacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    FilterChip(
                                      label: const Text('Favorites'),
                                      avatar: const Icon(
                                        Icons.star_rounded,
                                        size: 17,
                                      ),
                                      selected: favoritesOnly,
                                      onSelected: (value) => setDialogState(
                                        () => favoritesOnly = value,
                                      ),
                                    ),
                                    DropdownButton<String>(
                                      value: collectionFilter ?? '',
                                      hint: const Text('All collections'),
                                      underline: const SizedBox.shrink(),
                                      items: [
                                        const DropdownMenuItem(
                                          value: '',
                                          child: Text('All collections'),
                                        ),
                                        for (final name
                                            in collections.values
                                                .whereType<String>()
                                                .toSet()
                                                .toList()
                                              ..sort())
                                          DropdownMenuItem(
                                            value: name,
                                            child: Text(name),
                                          ),
                                      ],
                                      onChanged: (value) => setDialogState(
                                        () => collectionFilter =
                                            value == null || value.isEmpty
                                            ? null
                                            : value,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: StudioDropdownField<String>(
                                      initialValue: meterFilter ?? '',
                                      isDense: true,
                                      decoration: const InputDecoration(
                                        labelText: 'Meter',
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 8,
                                        ),
                                      ),
                                      items: [
                                        const DropdownMenuItem(
                                          value: '',
                                          child: Text('Any meter'),
                                        ),
                                        for (final String meter in meterOptions)
                                          DropdownMenuItem(
                                            value: meter,
                                            child: Text(meter),
                                          ),
                                      ],
                                      onChanged: (String? value) =>
                                          setDialogState(
                                            () => meterFilter =
                                                value == null || value.isEmpty
                                                ? null
                                                : value,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: StudioDropdownField<String>(
                                      initialValue: tempoFilter,
                                      isDense: true,
                                      decoration: const InputDecoration(
                                        labelText: 'Tempo',
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 8,
                                        ),
                                      ),
                                      items: const <DropdownMenuItem<String>>[
                                        DropdownMenuItem(
                                          value: '',
                                          child: Text('Any tempo'),
                                        ),
                                        DropdownMenuItem(
                                          value: 'slow',
                                          child: Text('Up to 80 BPM'),
                                        ),
                                        DropdownMenuItem(
                                          value: 'mid',
                                          child: Text('81–110 BPM'),
                                        ),
                                        DropdownMenuItem(
                                          value: 'fast',
                                          child: Text('111–140 BPM'),
                                        ),
                                        DropdownMenuItem(
                                          value: 'very-fast',
                                          child: Text('141+ BPM'),
                                        ),
                                      ],
                                      onChanged: (String? value) =>
                                          setDialogState(
                                            () => tempoFilter = value ?? '',
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  Expanded(
                                    child: StudioDropdownField<String>(
                                      initialValue: styleFilter ?? '',
                                      isDense: true,
                                      decoration: const InputDecoration(
                                        labelText: 'Style',
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 8,
                                        ),
                                      ),
                                      items: [
                                        const DropdownMenuItem(
                                          value: '',
                                          child: Text('Any style'),
                                        ),
                                        for (final style
                                            in styles.values
                                                .whereType<String>()
                                                .toSet()
                                                .toList()
                                              ..sort())
                                          DropdownMenuItem(
                                            value: style,
                                            child: Text(style),
                                          ),
                                      ],
                                      onChanged: (value) => setDialogState(
                                        () => styleFilter =
                                            value == null || value.isEmpty
                                            ? null
                                            : value,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: StudioDropdownField<int?>(
                                      initialValue: difficultyFilter,
                                      isDense: true,
                                      decoration: const InputDecoration(
                                        labelText: 'Level',
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 8,
                                        ),
                                      ),
                                      items: const [
                                        DropdownMenuItem<int?>(
                                          value: null,
                                          child: Text('Any level'),
                                        ),
                                        DropdownMenuItem<int?>(
                                          value: 1,
                                          child: Text('1 · Beginner'),
                                        ),
                                        DropdownMenuItem<int?>(
                                          value: 2,
                                          child: Text('2 · Easy'),
                                        ),
                                        DropdownMenuItem<int?>(
                                          value: 3,
                                          child: Text('3 · Mid'),
                                        ),
                                        DropdownMenuItem<int?>(
                                          value: 4,
                                          child: Text('4 · Advanced'),
                                        ),
                                        DropdownMenuItem<int?>(
                                          value: 5,
                                          child: Text('5 · Expert'),
                                        ),
                                      ],
                                      onChanged: (value) => setDialogState(
                                        () => difficultyFilter = value,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Expanded(
                        flex: 2,
                        child: items.isEmpty
                            ? const Center(
                                child: Text('No saved projects yet.'),
                              )
                            : filtered.isEmpty
                            ? const Center(
                                child: Text('No projects match these filters.'),
                              )
                            : ListView.builder(
                                itemCount: filtered.length,
                                itemBuilder: (context, index) {
                                  final item = filtered[index];
                                  final Set<String> meters =
                                      projectMeters[item.id] ??
                                      const <String>{};
                                  final String meterLabel = meters.isEmpty
                                      ? 'Unknown meter'
                                      : meters.length == 1
                                      ? meters.single
                                      : 'Mixed meter';
                                  final String classification = <String>[
                                    if (styles[item.id] != null)
                                      styles[item.id]!,
                                    if (difficulties[item.id] != null)
                                      'Level ${difficulties[item.id]}',
                                  ].join(' · ');
                                  return ListTile(
                                    title: Text(
                                      item.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      '${collections[item.id] == null ? '' : '${collections[item.id]} · '}${classification.isEmpty ? '' : '$classification · '}$meterLabel · ${item.tempo} BPM · ${item.modified.toLocal().toString().substring(0, 16)}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    leading:
                                        MediaQuery.sizeOf(context).width < 600
                                        ? null
                                        : const Icon(Icons.music_note_outlined),
                                    trailing: IconButtonTheme(
                                      data: IconButtonThemeData(
                                        style: IconButton.styleFrom(
                                          minimumSize: const Size(32, 32),
                                          maximumSize: const Size(32, 32),
                                          padding: EdgeInsets.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip:
                                                'Edit style and difficulty',
                                            onPressed: () =>
                                                editProjectClassification(
                                                  item,
                                                  repository,
                                                  (style) => setDialogState(
                                                    () =>
                                                        styles[item.id] = style,
                                                  ),
                                                  (level) => setDialogState(
                                                    () =>
                                                        difficulties[item.id] =
                                                            level,
                                                  ),
                                                ),
                                            icon: const Icon(
                                              Icons.tune_rounded,
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Delete saved project',
                                            icon: const Icon(
                                              Icons.delete_outline_rounded,
                                            ),
                                            onPressed: () async {
                                              final confirmed =
                                                  await showAppConfirmation(
                                                    context: context,
                                                    title:
                                                        'Delete “${item.name}”?',
                                                    description: 'Delete this saved project from the library? Open editor tabs will remain as unsaved drafts.',
                                                    confirmLabel:
                                                        'Delete project',
                                                    destructive: true,
                                                  );
                                              if (!confirmed ||
                                                  !mounted ||
                                                  !context.mounted) {
                                                return;
                                              }
                                              try {
                                                await repository.remove(
                                                  item.id,
                                                );
                                                if (!mounted ||
                                                    !context.mounted) {
                                                  return;
                                                }
                                                final tabs =
                                                    ProjectTabsScope.maybeOf(
                                                      this.context,
                                                    );
                                                if (tabs?.onProjectRemoved !=
                                                    null) {
                                                  tabs!.onProjectRemoved!(
                                                    item.id,
                                                  );
                                                } else if (ref
                                                        .read(
                                                          editorControllerProvider,
                                                        )
                                                        .pattern
                                                        .id ==
                                                    item.id) {
                                                  ref
                                                      .read(
                                                        savedPatternProvider
                                                            .notifier,
                                                      )
                                                      .clearSavedCopy();
                                                }
                                                setDialogState(() {
                                                  items.removeWhere(
                                                    (p) => p.id == item.id,
                                                  );
                                                  favorites.remove(item.id);
                                                  collections.remove(item.id);
                                                  styles.remove(item.id);
                                                  difficulties.remove(item.id);
                                                  projectMeters.remove(item.id);
                                                });
                                              } catch (error) {
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(
                                                    context,
                                                  ).showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        'Could not delete project: $error',
                                                      ),
                                                    ),
                                                  );
                                                }
                                              }
                                            },
                                          ),
                                          IconButton(
                                            tooltip: 'Edit collection',
                                            onPressed: () =>
                                                editProjectCollection(
                                                  item,
                                                  repository,
                                                  (name) => setDialogState(
                                                    () => collections[item.id] =
                                                        name,
                                                  ),
                                                ),
                                            icon: const Icon(
                                              Icons.folder_outlined,
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: favorites.contains(item.id)
                                                ? 'Remove from favorites'
                                                : 'Add to favorites',
                                            onPressed: () async {
                                              final next = !favorites.contains(
                                                item.id,
                                              );
                                              await repository.setFavorite(
                                                item.id,
                                                next,
                                              );
                                              setDialogState(() {
                                                if (next) {
                                                  favorites.add(item.id);
                                                } else {
                                                  favorites.remove(item.id);
                                                }
                                              });
                                            },
                                            icon: Icon(
                                              favorites.contains(item.id)
                                                  ? Icons.star_rounded
                                                  : Icons.star_outline_rounded,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    onTap: () =>
                                        Navigator.pop(context, item.id),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton.icon(
                    onPressed: () => Navigator.pop(context, '__import__'),
                    icon: const Icon(Icons.file_open_outlined, size: 17),
                    label: const Text('Import project or Guitar Pro'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ],
              );
            },
          ),
        );
        Future<void>.delayed(
          const Duration(seconds: 1),
          searchController.dispose,
        );
        if (id == null) return;
        if (id == '__import__') {
          await action('import');
          return;
        }
        final loaded = await repository.loadRevision(id);
        if (!mounted) return;
        final ProjectTabsScope? tabs = ProjectTabsScope.maybeOf(context);
        if (tabs != null) {
          tabs.openProject(loaded.pattern, revision: loaded.revision);
        } else {
          controller.openPattern(loaded.pattern);
          ref
              .read(savedPatternProvider.notifier)
              .mark(loaded.pattern, loaded.revision);
        }
      case 'project-file':
        await export(
          Uint8List.fromList(utf8.encode(PatternCodec.encode(pattern))),
          'ost',
          'application/vnd.ostinato.project+json',
        );
      case 'assignment-export':
        final PracticeAssignment? assignment = await assignmentDialog(pattern);
        if (assignment == null) return;
        await export(
          Uint8List.fromList(utf8.encode(assignment.encode())),
          'osttask',
          'application/vnd.ostinato.assignment+json',
          suggestedName: assignment.title,
        );
      case 'assignment-import':
        if (!await allowSwitch()) return;
        final XFile? taskFile = await openFile(
          acceptedTypeGroups: <XTypeGroup>[
            const XTypeGroup(
              label: 'Ostinato assignment',
              extensions: <String>['osttask'],
            ),
          ],
        );
        if (taskFile == null) return;
        if (await taskFile.length() > PracticeAssignment.maxFileBytes) {
          throw const FormatException('Assignment file is too large.');
        }
        final PracticeAssignment assignment = PracticeAssignment.decode(
          await taskFile.readAsString(),
        );
        if (!mounted) return;
        var startTick = 0;
        for (int index = 0; index < assignment.firstMeasure - 1; index++) {
          startTick += assignment.pattern.measures[index].lengthTicks;
        }
        var endTick = startTick;
        for (
          int index = assignment.firstMeasure - 1;
          index < assignment.lastMeasure;
          index++
        ) {
          endTick += assignment.pattern.measures[index].lengthTicks;
        }
        final TimelineRangeSelection range = TimelineRangeSelection(
          startTick: startTick.toDouble(),
          endTick: endTick.toDouble(),
        );
        final tabs = ProjectTabsScope.maybeOf(context);
        if (tabs == null) {
          openImportedProject(assignment.pattern);
          controller.selectNotes(
            const <NoteSelection>[],
            origin: SelectionOrigin.grid,
            range: range,
            loopRange: range,
          );
        } else {
          tabs.openProject(assignment.pattern, loopRange: range);
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Assignment “${assignment.title}” · measures '
                '${assignment.firstMeasure}–${assignment.lastMeasure}. '
                '${assignment.instructions}',
              ),
              duration: const Duration(seconds: 8),
            ),
          );
        }
      case 'video':
        await ref.read(playbackProvider.notifier).stop();
        if (!mounted) return;
        final video = await showDialog<VideoFile>(
          context: context,
          barrierDismissible: false,
          builder: (_) =>
              VideoExportDialog(state: ref.read(editorControllerProvider)),
        );
        if (video != null && mounted) {
          await export(video.bytes, video.extension, video.mime);
        }
      case 'wav':
        final bank = await DrumSampleBank.load(
          keys: DrumSamples.keysForPattern(pattern),
        );
        await export(
          await PatternAudio.renderCooperatively(pattern, bank: bank),
          'wav',
          'audio/wav',
        );
      case 'png':
        final palette = context.studio.copyWith(
          textPrimary: Colors.black,
          textSecondary: Colors.black54,
          gridPrimary: Colors.black45,
          inactiveNote: Colors.black87,
          accent: Colors.black,
        );
        final painter = StaffPainter(
          pattern: ref.read(editorControllerProvider).scorePattern,
          palette: palette,
          voicing: ref.read(editorControllerProvider).voicing,
        );
        if (painter.width > 16000) {
          throw StateError(
            'PNG export supports scores up to 16000 pixels wide. Export the project file for longer projects.',
          );
        }
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        final size = Size(painter.width + 24, painter.renderedHeight + 60);
        canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
        final title = TextPainter(
          text: TextSpan(
            text: '${pattern.name} · ${pattern.tempo} BPM',
            style: StudioTypography.numeric(
              const TextStyle(
                fontFamily: 'Inter',
                fontSize: 18,
                color: Colors.black,
              ),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: size.width - 32);
        title.paint(canvas, const Offset(16, 12));
        canvas.translate(12, 44);
        painter.paint(canvas, Size(painter.width, painter.renderedHeight));
        final picture = recorder.endRecording();
        final image = await picture.toImage(
          size.width.ceil(),
          size.height.ceil(),
        );
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        picture.dispose();
        if (bytes == null) throw StateError('Could not render score image.');
        await export(bytes.buffer.asUint8List(), 'png', 'image/png');
      case 'pdf':
        final state = ref.read(editorControllerProvider);
        await export(
          await buildScorePdf(
            pattern: state.scorePattern,
            voicing: state.voicing,
          ),
          'pdf',
          'application/pdf',
        );
      case 'import':
        if (!await allowSwitch()) return;
        final file = await openFile(
          acceptedTypeGroups: const [
            XTypeGroup(
              label: 'GraphBeat project or Guitar Pro',
              extensions: ['ost', 'json', ...guitarProExtensions],
            ),
          ],
        );
        if (file == null || !mounted) return;
        final extension = file.name.split('.').last.toLowerCase();
        if (guitarProExtensions.contains(extension)) {
          await _openGuitarPro(file);
          return;
        }
        if (await file.length() > PatternCodec.maxProjectFileBytes) {
          throw const FormatException('Project file is too large.');
        }
        final loaded = PatternCodec.decode(await file.readAsString());
        if (mounted) openImportedProject(loaded);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.showButton) return const SizedBox.shrink();
    final pattern = ref.watch(editorControllerProvider).pattern;
    final saved = ref.watch(savedPatternProvider);
    final saving = ref.watch(savingProjectProvider);
    final canExport =
        kIsWeb ||
        ![
          TargetPlatform.android,
          TargetPlatform.iOS,
        ].contains(defaultTargetPlatform);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.hasProject)
          IconButton(
            tooltip: 'Save project',
            style: IconButton.styleFrom(
              shape: const CircleBorder(),
              side: BorderSide(color: context.studio.borderStrong),
            ),
            onPressed: busy || saving ? null : () => run(() => action('save')),
            icon: const Icon(Icons.save_outlined, size: 20),
          ),
        if (!widget.saveOnly)
          PopupMenuButton<String>(
            tooltip: 'Projects and export',
            enabled: !busy,
            onSelected: (v) => run(() => action(v)),
            icon: const Icon(Icons.folder_open_outlined, size: 20),
            itemBuilder: (_) => [
              if (widget.hasProject)
                PopupMenuItem(
                  enabled: false,
                  child: Text(
                    pattern == saved ? 'Saved locally' : 'Unsaved changes',
                  ),
                ),
              for (final item in [
                ('new', 'New project'),
                ('open', 'Open library'),
                if (widget.hasProject) ('rename', 'Rename'),
                ('import', 'Import project file'),
                if (widget.hasProject)
                  ('project-file', 'Export project file (.ost)'),
                ('assignment-import', 'Open practice assignment (.osttask)'),
                if (widget.hasProject) ...[
                  (
                    'assignment-export',
                    'Create practice assignment (.osttask)',
                  ),
                  ('wav', 'Export WAV'),
                  ('video', 'Export video'),
                  ('png', 'Export score PNG'),
                  ('pdf', 'Export score PDF'),
                ],
              ])
                PopupMenuItem(
                  value: item.$1,
                  enabled:
                      canExport ||
                      ![
                        'project-file',
                        'assignment-import',
                        'assignment-export',
                        'wav',
                        'video',
                        'png',
                        'pdf',
                      ].contains(item.$1),
                  child: Text(item.$2),
                ),
            ],
          ),
      ],
    );
  }
}
