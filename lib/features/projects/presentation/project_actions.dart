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
import '../../playback/domain/pattern_audio.dart';
import '../../playback/data/drum_sample_bank.dart';
import '../data/project_database.dart';
import '../data/pattern_codec.dart';
import '../data/project_templates.dart';
import 'project_tab_scope.dart';
import 'score_pdf_export.dart';

final projectDatabaseProvider = Provider<ProjectDatabase>((ref) {
  final db = ProjectDatabase();
  ref.onDispose(() {
    db.close();
  });
  return db;
});
final savedPatternProvider = NotifierProvider<SavedPattern, DrumPattern?>(
  SavedPattern.new,
);

/// Точный успешно сохранённый snapshot для консервативного dirty indicator.
class SavedPattern extends Notifier<DrumPattern?> {
  @override
  DrumPattern? build() => null;

  /// Запоминает именно успешно записанный снимок. Последующая правка остаётся dirty даже при медленном save.
  void mark(DrumPattern pattern) => state = pattern;
}

/// Диалоги библиотеки/обмена и файловые побочные эффекты, отделённые от музыки.
class ProjectActions extends ConsumerStatefulWidget {
  const ProjectActions({super.key});
  @override
  ConsumerState<ProjectActions> createState() => _ProjectActionsState();
}

class _ProjectActionsState extends ConsumerState<ProjectActions> {
  bool busy = false;
  bool get dirty =>
      ref.read(savedPatternProvider) !=
      ref.read(editorControllerProvider).pattern;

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
    ProjectDatabase db,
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
    await db.setCollection(project.id, next);
    onSaved(next.trim().isEmpty ? null : next.trim());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Collection saved. Reopen the library to refresh.'),
      ),
    );
  }

  /// Разрешает смену проекта без диалога только при совпадении с последним сохранённым снимком.
  Future<bool> allowSwitch() async =>
      !dirty ||
      await showAppConfirmation(
        context: context,
        title: 'Leave unsaved changes?',
        description:
            'Save this project first to keep your edits in the library.',
        confirmLabel: 'Discard changes',
        destructive: true,
      );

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

  /// Запрашивает путь/скачивание через file_selector; отмена не считается ошибкой.
  Future<void> export(Uint8List bytes, String extension, String mime) async {
    final p = ref.read(editorControllerProvider).pattern;
    final filename =
        '${p.name.replaceAll(RegExp(r'[^\w\s-]'), '').trim().replaceAll(' ', '_')}.$extension';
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
        await ref.read(projectDatabaseProvider).save(pattern);
        ref.read(savedPatternProvider.notifier).mark(pattern);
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
          tabs.openProject(newProject);
        } else {
          controller.openPattern(newProject);
        }
      case 'rename':
        final name = await nameDialog('Rename project', pattern.name);
        if (name != null && mounted) controller.rename(name);
      case 'open':
        if (!mounted) return;
        final db = ref.read(projectDatabaseProvider);
        final items = await db.listProjects();
        if (!mounted) return;
        var favoritesOnly = false;
        String? collectionFilter;
        final collections = <String, String?>{
          for (final item in items) item.id: item.collection,
        };
        final favorites = items
            .where((item) => item.favorite)
            .map((item) => item.id)
            .toSet();
        final id = await showDialog<String>(
          context: context,
          builder: (context) => StatefulBuilder(
            builder: (context, setDialogState) {
              return AlertDialog(
                title: const Text('Project library'),
                content: SizedBox(
                  width: 440,
                  height: 360,
                  child: Column(
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            FilterChip(
                              label: const Text('Favorites'),
                              avatar: const Icon(Icons.star_rounded, size: 17),
                              selected: favoritesOnly,
                              onSelected: (value) =>
                                  setDialogState(() => favoritesOnly = value),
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
                      Expanded(
                        child: items.isEmpty
                            ? const Center(
                                child: Text('No saved projects yet.'),
                              )
                            : ListView(
                                children: [
                                  for (final item in items)
                                    if ((!favoritesOnly ||
                                            favorites.contains(item.id)) &&
                                        (collectionFilter == null ||
                                            collections[item.id] ==
                                                collectionFilter))
                                      ListTile(
                                        title: Text(item.name),
                                        subtitle: Text(
                                          '${collections[item.id] == null ? '' : '${collections[item.id]} · '}${item.tempo} BPM · ${item.modified.toLocal().toString().substring(0, 16)}',
                                        ),
                                        leading: const Icon(
                                          Icons.music_note_outlined,
                                        ),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              tooltip: 'Edit collection',
                                              onPressed: () =>
                                                  editProjectCollection(
                                                    item,
                                                    db,
                                                    (name) => setDialogState(
                                                      () =>
                                                          collections[item.id] =
                                                              name,
                                                    ),
                                                  ),
                                              icon: const Icon(
                                                Icons.folder_outlined,
                                              ),
                                            ),
                                            IconButton(
                                              tooltip:
                                                  favorites.contains(item.id)
                                                  ? 'Remove from favorites'
                                                  : 'Add to favorites',
                                              onPressed: () async {
                                                final next = !favorites
                                                    .contains(item.id);
                                                await db.setFavorite(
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
                                                    : Icons
                                                          .star_outline_rounded,
                                              ),
                                            ),
                                          ],
                                        ),
                                        onTap: () =>
                                            Navigator.pop(context, item.id),
                                      ),
                                  if (favoritesOnly && favorites.isEmpty)
                                    const Padding(
                                      padding: EdgeInsets.all(24),
                                      child: Text('No favorite projects yet.'),
                                    ),
                                ],
                              ),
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
              );
            },
          ),
        );
        if (id == null) return;
        final loaded = await db.load(id);
        if (!mounted) return;
        final ProjectTabsScope? tabs = ProjectTabsScope.maybeOf(context);
        if (tabs != null) {
          tabs.openProject(loaded, markSaved: true);
        } else {
          controller.openPattern(loaded);
          ref.read(savedPatternProvider.notifier).mark(loaded);
        }
      case 'project-file':
        await export(
          Uint8List.fromList(utf8.encode(PatternCodec.encode(pattern))),
          'ost',
          'application/vnd.ostinato.project+json',
        );
      case 'wav':
        final bank = await DrumSampleBank.load();
        await export(
          PatternAudio.render(pattern, bank: bank),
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
          grid: ref.read(editorControllerProvider).grid,
          voicing: ref.read(editorControllerProvider).voicing,
        );
        if (painter.width > 16000) {
          throw StateError(
            'PNG export supports scores up to 16000 pixels wide. Export the project file for longer projects.',
          );
        }
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        final size = Size(painter.width + 24, StaffPainter.height + 60);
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
        painter.paint(canvas, Size(painter.width, StaffPainter.height));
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
            grid: state.grid,
            voicing: state.voicing,
          ),
          'pdf',
          'application/pdf',
        );
      case 'import':
        if (!await allowSwitch()) return;
        final file = await openFile(
          acceptedTypeGroups: [
            const XTypeGroup(
              label: 'Ostinato project',
              extensions: ['ost', 'json'],
              mimeTypes: ['application/json'],
              uniformTypeIdentifiers: ['public.json'],
            ),
          ],
        );
        if (file == null) return;
        if (await file.length() > PatternCodec.maxProjectCharacters) {
          throw const FormatException('Project file is too large.');
        }
        final loaded = PatternCodec.decode(await file.readAsString());
        if (mounted) controller.openPattern(loaded);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pattern = ref.watch(editorControllerProvider).pattern;
    final saved = ref.watch(savedPatternProvider);
    final canExport =
        kIsWeb ||
        ![
          TargetPlatform.android,
          TargetPlatform.iOS,
        ].contains(defaultTargetPlatform);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Save project',
          style: IconButton.styleFrom(
            shape: const CircleBorder(),
            side: BorderSide(color: context.studio.borderStrong),
          ),
          onPressed: busy ? null : () => run(() => action('save')),
          icon: const Icon(Icons.save_outlined, size: 20),
        ),
        PopupMenuButton<String>(
          tooltip: 'Projects and export',
          enabled: !busy,
          onSelected: (v) => run(() => action(v)),
          icon: const Icon(Icons.folder_open_outlined, size: 20),
          itemBuilder: (_) => [
            PopupMenuItem(
              enabled: false,
              child: Text(
                pattern == saved ? 'Saved locally' : 'Unsaved changes',
              ),
            ),
            for (final item in [
              ('new', 'New project'),
              ('open', 'Open library'),
              ('rename', 'Rename'),
              ('import', 'Import project file'),
              ('project-file', 'Export project file (.ost)'),
              ('wav', 'Export WAV'),
              ('png', 'Export score PNG'),
              ('pdf', 'Export score PDF'),
            ])
              PopupMenuItem(
                value: item.$1,
                enabled:
                    canExport ||
                    !['project-file', 'wav', 'png', 'pdf'].contains(item.$1),
                child: Text(item.$2),
              ),
          ],
        ),
      ],
    );
  }
}
