import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../projects/presentation/project_tab_scope.dart';
import '../domain/learning_catalog.dart';
import '../data/learning_progress.dart';
import 'guide_article_view.dart';

Future<void> showLearningCenter(
  BuildContext context, {
  String topic = 'orientation',
  ValueChanged<String>? onStartLesson,
}) async {
  final start = onStartLesson ?? ProjectTabsScope.maybeOf(context)?.startLesson;
  final lesson = await showDialog<String>(
    context: context,
    builder: (_) =>
        LearningCenter(initialTopic: topic, canStartLesson: start != null),
  );
  if (lesson != null) start?.call(lesson);
}

class LearningCenter extends ConsumerStatefulWidget {
  const LearningCenter({
    super.key,
    this.initialTopic = 'orientation',
    this.canStartLesson = true,
  });
  final String initialTopic;
  final bool canStartLesson;
  @override
  ConsumerState<LearningCenter> createState() => _LearningCenterState();
}

class _LearningCenterState extends ConsumerState<LearningCenter> {
  late String _topic = widget.initialTopic;
  final _query = TextEditingController();
  final _scroll = ScrollController();
  final _positions = <String, double>{};
  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _select(String id) {
    if (_scroll.hasClients) _positions[_topic] = _scroll.offset;
    setState(() {
      _topic = id;
      _query.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        _scroll.jumpTo(
          (_positions[id] ?? 0).clamp(0, _scroll.position.maxScrollExtent),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final progress = ref.watch(learningProgressProvider);
    final store = ref.read(learningProgressProvider.notifier);
    final lang = store.language;
    final en = lang == 'en';
    final p = Theme.of(context).extension<StudioPalette>()!;
    final catalog = ref.watch(learningCatalogProvider);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: p.borderStrong),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180, maxHeight: 800),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.menu_book_outlined, size: 23),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      en ? 'Learning Center' : 'Центр обучения',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        store.update({'language': en ? 'ru' : 'en'}),
                    child: Text(en ? 'RU' : 'EN'),
                  ),
                  IconButton(
                    tooltip: en ? 'Close' : 'Закрыть',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                key: const ValueKey('guide-search'),
                controller: _query,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search, size: 20),
                  hintText: en
                      ? 'Search topics, shortcuts or actions'
                      : 'Найти тему, действие или сочетание клавиш',
                  suffixIcon: _query.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _query.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.close, size: 17),
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: catalog.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, _) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          en
                              ? 'The guide could not load.'
                              : 'Не удалось загрузить руководство.',
                        ),
                        TextButton(
                          onPressed: () =>
                              ref.invalidate(learningCatalogProvider),
                          child: Text(en ? 'Retry' : 'Повторить'),
                        ),
                      ],
                    ),
                  ),
                  data: (data) => LayoutBuilder(
                    builder: (context, box) {
                      final article =
                          data.articles
                              .where((a) => a.id == _topic)
                              .firstOrNull ??
                          data.articles.first;
                      final query = _query.text.trim();
                      final results =
                          data.articles
                              .where((a) => a.searchScore(query, lang) >= 0)
                              .toList()
                            ..sort(
                              (a, b) => b
                                  .searchScore(query, lang)
                                  .compareTo(a.searchScore(query, lang)),
                            );
                      final nav = ListView(
                        children: [
                          for (final a in data.articles)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: ListTile(
                                dense: true,
                                selected: _topic == a.id,
                                selectedTileColor: p.surfaceInteractive,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                title: Text(
                                  a.name(lang),
                                  style: const TextStyle(fontSize: 12),
                                ),
                                onTap: () => _select(a.id),
                              ),
                            ),
                          const Divider(),
                          TextButton.icon(
                            icon: const Icon(Icons.restart_alt, size: 16),
                            label: Text(
                              en
                                  ? 'Reset learning progress'
                                  : 'Сбросить прогресс',
                            ),
                            onPressed: () async {
                              final reset = await showDialog<bool>(
                                context: context,
                                builder: (c) => AlertDialog(
                                  title: Text(
                                    en
                                        ? 'Reset learning?'
                                        : 'Сбросить обучение?',
                                  ),
                                  content: Text(
                                    en
                                        ? 'Projects and practice history stay unchanged.'
                                        : 'Проекты и история тренировок сохранятся.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(c, false),
                                      child: Text(en ? 'Cancel' : 'Отмена'),
                                    ),
                                    TextButton(
                                      onPressed: () => Navigator.pop(c, true),
                                      child: Text(en ? 'Reset' : 'Сбросить'),
                                    ),
                                  ],
                                ),
                              );
                              if (reset == true) store.reset();
                            },
                          ),
                        ],
                      );
                      final content = query.isNotEmpty
                          ? ListView(
                              children: [
                                Text(
                                  '${results.length} ${en ? 'results' : 'результатов'}',
                                  style: TextStyle(color: p.textSecondary),
                                ),
                                if (results.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Text(
                                      en
                                          ? 'Try “loop”, “select”, “save” or an instrument name.'
                                          : 'Попробуйте «луп», «выделить», «сохранить» или название инструмента.',
                                    ),
                                  ),
                                for (final a in results)
                                  ListTile(
                                    title: Text(a.name(lang)),
                                    subtitle: Text(
                                      a
                                          .body(lang)
                                          .replaceAll(RegExp(r'[#*`|]'), ' ')
                                          .substring(
                                            0,
                                            a.body(lang).length.clamp(0, 120),
                                          ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: const Icon(Icons.chevron_right),
                                    onTap: () => _select(a.id),
                                  ),
                              ],
                            )
                          : SingleChildScrollView(
                              controller: _scroll,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    article.name(lang),
                                    style: const TextStyle(
                                      fontSize: 25,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (article.id == 'orientation') ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      en
                                          ? 'Write it. Hear it. Save it.'
                                          : 'Запишите. Послушайте. Сохраните.',
                                      style: TextStyle(color: p.textSecondary),
                                    ),
                                    const SizedBox(height: 18),
                                    Wrap(
                                      spacing: 10,
                                      runSpacing: 10,
                                      children: [
                                        for (final lesson in data.lessons)
                                          SizedBox(
                                            width: box.maxWidth < 500
                                                ? box.maxWidth - 4
                                                : 240,
                                            child: Card(
                                              color: p.canvas,
                                              elevation: 0,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                side: BorderSide(
                                                  color: p.border,
                                                ),
                                              ),
                                              child: InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                onTap: widget.canStartLesson
                                                    ? () => Navigator.pop(
                                                        context,
                                                        lesson.id,
                                                      )
                                                    : null,
                                                child: Padding(
                                                  padding: const EdgeInsets.all(
                                                    16,
                                                  ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Row(
                                                        children: [
                                                          Icon(
                                                            store.lesson(
                                                                      lesson.id,
                                                                    )['completedVersion'] ==
                                                                    lesson
                                                                        .version
                                                                ? Icons
                                                                      .check_circle_outline
                                                                : Icons
                                                                      .play_circle_outline,
                                                            size: 23,
                                                          ),
                                                          const Spacer(),
                                                          Text(
                                                            '${lesson.minutes} ${en ? 'min' : 'мин'}',
                                                            style: TextStyle(
                                                              color: p
                                                                  .textSecondary,
                                                              fontSize: 12,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                      const SizedBox(
                                                        height: 12,
                                                      ),
                                                      Text(
                                                        lesson.title(lang),
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                      ),
                                                      const SizedBox(height: 8),
                                                      Text(
                                                        store.lesson(
                                                                  lesson.id,
                                                                )['completedVersion'] ==
                                                                lesson.version
                                                            ? (en
                                                                  ? 'Repeat lesson →'
                                                                  : 'Повторить урок →')
                                                            : store.lesson(
                                                                    lesson.id,
                                                                  )['step'] !=
                                                                  null
                                                            ? (en
                                                                  ? 'Continue lesson →'
                                                                  : 'Продолжить урок →')
                                                            : (en
                                                                  ? 'Start lesson →'
                                                                  : 'Начать урок →'),
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          color:
                                                              p.textSecondary,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                  if (article.id != 'orientation' &&
                                      widget.canStartLesson)
                                    Wrap(
                                      children: [
                                        for (final lesson in data.lessons.where(
                                          (l) => l.topic == article.id,
                                        ))
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 12,
                                              right: 8,
                                            ),
                                            child: OutlinedButton.icon(
                                              onPressed: () => Navigator.pop(
                                                context,
                                                lesson.id,
                                              ),
                                              icon: const Icon(
                                                Icons.play_arrow,
                                                size: 16,
                                              ),
                                              label: Text(lesson.title(lang)),
                                            ),
                                          ),
                                      ],
                                    ),
                                  GuideArticleView(text: article.body(lang)),
                                  const SizedBox(height: 20),
                                  const Divider(),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      for (final id in article.related)
                                        if (data.articles.any(
                                          (a) => a.id == id,
                                        ))
                                          TextButton(
                                            onPressed: () => _select(id),
                                            child: Text(
                                              data.articles
                                                  .firstWhere((a) => a.id == id)
                                                  .name(lang),
                                            ),
                                          ),
                                    ],
                                  ),
                                  Text(
                                    en
                                        ? 'Available offline after the guide assets are loaded. Progress is local to this browser.'
                                        : 'Работает без внешнего сервиса после загрузки материалов. Прогресс хранится в этом браузере.',
                                    style: TextStyle(
                                      color: p.textDisabled,
                                      fontSize: 11,
                                    ),
                                  ),
                                  if (!store.storageAvailable)
                                    Text(
                                      en
                                          ? 'Storage is unavailable; progress lasts for this session.'
                                          : 'Хранилище недоступно: прогресс сохранится только в текущем сеансе.',
                                      style: TextStyle(color: p.textSecondary),
                                    ),
                                ],
                              ),
                            );
                      return box.maxWidth < 720
                          ? Column(
                              children: [
                                DropdownButton<String>(
                                  isExpanded: true,
                                  value: article.id,
                                  items: [
                                    for (final a in data.articles)
                                      DropdownMenuItem(
                                        value: a.id,
                                        child: Text(
                                          a.name(lang),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) _select(v);
                                  },
                                ),
                                Expanded(child: content),
                              ],
                            )
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(width: 200, child: nav),
                                VerticalDivider(width: 28, color: p.border),
                                Expanded(child: content),
                              ],
                            );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.school_outlined, size: 15, color: p.textSecondary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      en
                          ? 'Learn at your own pace. Your projects remain yours.'
                          : 'Учитесь в своём темпе. Ваши проекты остаются на месте.',
                      style: TextStyle(fontSize: 11, color: p.textSecondary),
                    ),
                  ),
                  Text(
                    '${progress.keys.where((k) => k.startsWith('lesson:') && progress[k] is Map && (progress[k] as Map)['completedVersion'] != null).length} ${en ? 'completed' : 'пройдено'}',
                    style: TextStyle(fontSize: 11, color: p.textSecondary),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
