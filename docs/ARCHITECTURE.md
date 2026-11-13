# Архитектура и сопровождение

## Поток данных

`main → _Startup.restore → root ProviderContainer → OstinatoApp → ProjectTabsHost`

Startup открывает локальную библиотеку до отображения редактора. Последний
сохранённый проект восстанавливается как первая вкладка и отмечается как saved
snapshot. `ProjectTabsHost` создаёт дочерний ProviderContainer для каждой
вкладки; контейнеры наследуют общие сервисы/ProjectDatabase от root container,
но отдельно переопределяют editor, playback и saved-pattern providers. При
ошибке восстановления пользователь видит Retry. Неудачный контейнер освобождается.

`UI gesture → geometry → EditorController → PatternEditing → immutable pattern`

Riverpod уведомляет сетку, стан и транспорт. Музыкальное изменение создаёт новый
pattern; presentation playback синхронизирует актуальное состояние. Темп,
метроном, click-only, частота метронома и loop обновляются в работающем Web Audio
engine без остановки воспроизведения. Выделение, zoom, Grid/Mode и высота строк
не меняют музыкальные данные.

`Play → immutable snapshot → PatternAudio.render → PCM WAV → AudioPlayer`

`Save → ProjectDatabase.transaction → Projects + Bars + Hits → saved snapshot`

`New/Open project → ProjectTabsScope → ProjectTabsHost → отдельный editor session`

## Слои и ответственность

- Domain editor: музыкальные сущности и чистые преобразования, без Flutter.
- Presentation editor: Riverpod state, callbacks, координаты, Canvas и диалоги.
- Data projects: нормализованный Drift и проверяемый переносимый JSON.
- Presentation projects: выбор файла, команды библиотеки, ошибки, экспорт PNG/PDF.
- Domain playback: детерминированный синтез и WAV-кодирование.
- Presentation playback: асинхронный запуск/остановка и позиция плеера.
- `DrumNote.articulation` хранит динамику (normal/accent/ghost/open), а отдельное
  `DrumNote.technique` — способ звукоизвлечения (standard/sideStick/rimshot/
  deadStroke/halfOpen/choked). Инструмент сообщает допустимые техники; модель
  проверяется на импорте и в контроллере. Это разделение не создаёт комбинаторный
  enum динамика×техника.
- Микшер хранится на `DrumPattern`; Web Audio применяет gain, accent gain и
  mute/solo при планировании дорожек. Изменения микшера пересоздают только
  будущие события и не останавливают транспорт.
- App/core: маршрутизация, дизайн-токены, шрифты и общие компоненты.

Project UI и экраны практики/диктанта работают через `ProjectRepository`.
`LocalProjectRepository` пока делегирует существующей SQLite базе и сохраняет её
проверенное поведение. Это точка подмены хранилища; remote adapter, учётные записи,
синхронизация, разрешение конфликтов и совместное редактирование не реализованы.

## EditorState и история

`pattern` содержит музыку, сохраняемую Grid subdivision, упорядоченный
`kitInstrumentIds` и директиву рёбер на каждой ноте. `visibleInstrumentIds`,
`grid`, `zoomPercent`, `selectedMeasureId`,
`selection`, `selectedNotes`, `selectionOrigin`, `selectionRange`, `loopRange`,
`canUndo`, `canRedo` описывают редактор и его выбор.
Коллекции музыкальных сущностей копируются в unmodifiable списки.

`_commit` записывает предыдущую партию/выделение в Undo, ограничивает стек
100 элементами, очищает Redo и публикует новое состояние. `_restore`
возвращает снимок без отката настроек отображения. Создание/открытие очищает
историю. Сохранение, экспорт и транспорт в Undo не входят.

Dirty определяется идентичностью текущего pattern и последнего успешно
сохранённого snapshot. Это консервативная проверка: семантически равная,
но отдельно созданная партия может считаться несохранённой. Если пользователь
изменил музыку во время save, завершение старой записи не помечает новую
версию сохранённой.

Каждая открытая вкладка сохраняет собственные `EditorController` и его Undo/Redo,
`PlaybackController`, saved snapshot и локальное состояние виджетов (вкладки
остаются смонтированы через `IndexedStack`). Проекты пишутся в общую браузерную
SQLite-библиотеку, но команды Save и Export читают состояние текущей вкладки.
При переключении вкладок playback предыдущей вкладки останавливается; при
закрытии несохранённой вкладки требуется подтверждение. Закрытие последней
вкладки создаёт новый пустой проект.

## SQLite

| Таблица | Поля | Ключ / связь |
| --- | --- | --- |
| Projects | id, name, tempo, grid, tempoRegions, kit, mix, samples, variations, favorite, collection, style, difficulty, created, modified | PK id |
| Bars | id, projectId, position, numerator, denominator, sectionName, teacherNote | PK id; projectId → Projects |
| Hits | id, barId, instrument, tick, duration, velocity, articulation, technique, beamDirective, teacherComment | PK id; barId → Bars |
| DictationSessions | id, completedAt, tempo, meter, settings, score, timing counts, target/response onsets | PK id |
| PracticeSessions | id, completedAt, project/range, starting/ending tempo, clean sets, duration, muted kit, reveal mode | PK id |

Внешние ключи включаются PRAGMA foreign_keys=ON при открытии. Cascade удаляет
зависимые строки. save сначала upsert метаданных проекта, затем заменяет его
такты/ноты в одной транзакции. Другие проекты не затрагиваются. load читает
проект и такты по position в одной транзакции; порядок нот не определяет ритм.

Текущая версия схемы 21. Миграция v1→v2 добавила сохраняемое поле Grid;
v2→v3 добавила `Hits.beamDirective` со значением по умолчанию `automatic`;
v3→v4 добавила `Projects.tempoRegions`; v4→v5 добавила `Projects.kit` с
пустым JSON-массивом для старых баз; v5→v6 добавила nullable `Bars.sectionName`;
v6→v7 добавила локальные метаданные избранного и коллекции; v7→v8 добавила
`DictationSessions` для локальной истории выполненных упражнений; v8→v9 добавила
`PracticeSessions` для занятий на сохранённых грувах; v9→v10 добавила `Projects.mix`
для уровней дорожек и акцентов, mute и solo; v10→v11 добавила `Projects.samples`
для встроенных пользовательских WAV-файлов; v11→v12 добавила `Projects.variations`
для альтернативных нотных рисунков; v12→v13 добавила локальные `Projects.style`
и `Projects.difficulty` для классификации грувов в библиотеке; v13→v14 добавила
nullable `Bars.teacherNote` для заметок к отдельным тактам; v14→v15 добавила
nullable `Hits.teacherComment` для заметок к отдельным нотам; v15→v16 добавила
`Hits.technique` со значением `standard` для существующих записей; v16→v17 добавила
`Hits.graceGroup`, v17→v18 — `Hits.rollSpec`, v18→v19 — nullable
`Hits.sticking` для индивидуальной аппликатуры R/L; v19→v20 добавила nullable
`Hits.exactTime` для рациональных onset/duration дробей; v20→v21 добавила
`Bars.tuplets` с пустым JSON-массивом для существующих тактов. Заметки входят в Undo/Redo и `.ost`.
Техника остаётся отдельной от динамики. Связанные форшлаги и измеренные rolls
сохраняются в основном рисунке и вариациях; старые JSON без этих полей читаются
с `null`.
При чтении старого пустого kit состав восстанавливается из стандартного набора
и инструментов существующих нот. Секция хранится на такте и экспортируется в
JSON v3+; микшер и portable WAV overrides входят в JSON v6. JSON v6 переносит
варианты и активный выбор; JSON v7 переносит заметки преподавателя к тактам,
JSON v8 — комментарии к нотам, JSON v9 — техники, JSON v10 — grace groups,
JSON v11 — measured rolls, JSON v12 — triple-stroke roll kind, JSON v13 —
per-note sticking, JSON v14 — точные рациональные note positions/durations,
JSON v15 — явные flat `TupletGroup` с точным ratio, слотами, beam policy и event links.
`DrumNote` хранит дроби наряду с integer compatibility projections; JSON и
SQLite сохраняют их без потерь, а WebAudio/WAV конвертируют в точное время и
округляют только до sample index. Контроллер создаёт, перенастраивает и снимает
flat `TupletGroup` как одну операцию Undo/Redo; экранная гравировка и PDF
отображают скобку и число из группы. Слоты используют точные дробные позиции;
в обычный notation glyph превращается нормальная длительность группы.
Варианты хранят собственные notes и tuplet links, а
а структура тактов, размеры, секции, темп, кит и микшер остаются общими.
В SQLite активный рисунок хранится в Bars/Hits, остальные снимки — в поле
Projects.variations. Сэмплы хранятся как
проверенные PCM WAV, а не как локальные файловые пути. Одинаковые соседние метки образуют один раздел. Избранное, коллекция, стиль и сложность
относятся к библиотеке браузера, остаются вне музыкальной модели и `.ost`;
upsert музыкального проекта не сбрасывает эти поля.
История диктанта независима от проектов и хранит условия задания и числовые
результаты вместе с исходными/введёнными onset ticks; обычное сохранение или
удаление проекта её не меняет.
Завершённая практика сохраняется отдельно: диапазон, изменение темпа, чистые
серии, длительность, mute-набор и progressive reveal. `.osttask` — переносимый
учебный пакет проекта с инструкциями и диапазоном тактов; при импорте он открывает
проект и выделяет диапазон. Связанный серверный журнал выполнения задания пока
отсутствует.
Новый формат сохраняет порядок всех настроенных дорожек, в том числе пустых;
скрытие дорожки остаётся только состоянием отображения.
Будущие изменения требуют увеличить schemaVersion и добавить onUpgrade вместе
с проверкой перехода существующей базы. Нельзя решать обновление удалением
пользовательской базы. `project_database.g.dart` генерируется
`dart run build_runner build`.

В этой рабочей папке поддерживаемая цель — web: SQLite WASM и worker выбираются
браузерным backend. Если постоянное хранилище недоступно и выбран inMemory,
приложение выдаёт ошибку вместо ложного сохранения. Worker/WASM включены локально.

## Асинхронность и аудио

Синтез не запускает удар через Timer. Он вычисляет абсолютный sample index
каждой ноты и суммирует сигналы в один буфер. Seed генератора шума фиксирован;
одинаковая музыка даёт одинаковый WAV. PCM ограничивается диапазоном [-1,1]
перед переводом в signed 16-bit little-endian. Максимум — 10 минут.

`compute(renderAudio, (pattern, click))` — общий Flutter entry point; на web
он не гарантирует отдельный isolate, поэтому длинная партия может задержать UI.
Допустимый предел защищает память, но это не гарантия низкой задержки.

PlaybackController использует generation counter. Stop, изменение pattern и
освобождение provider инвалидируют pending start. Каждый запуск владеет своим
AudioPlayer: старый async-result не должен останавливать новый плеер.
Подписки и предыдущий player освобождаются перед следующим запуском.

На web WebAudioEngine поддерживает transport tick и time anchor, чтобы применить
смену BPM, click/loop и click rate к текущему проигрыванию без перезапуска.
LoopRange отделён от `SelectionOrigin.objects`: выбор объектов не переносит
transport. Временные выделения сетки и стана используют абсолютные ticks;
новая граница loop может примениться в очереди, без скачка playhead назад.

Позиция приходит от AudioPlayer, переводится в ticks и берётся modulo totalTicks.
Это приблизительный визуальный курсор, не источник музыкального расписания.
Loop делает аудиобэкенд, и на его границе возможен gap. Ошибки отображаются
в состоянии, никакая успешная работа не симулируется.

## Экспорт и ограничения ресурсов

JSON описан в FILE_FORMAT.md. WAV рендерится без click. PNG вызывает StaffPainter
с белой палитрой. И PNG, и PDF учитывают ручные `BeamDirective`. PDF
(`score_pdf_export.dart`) строит SVG-пути партитуры и glyph Bravura/Inter, затем
вставляет векторное содержимое в размерную страницу PDF;
снимок экрана и растровые ноты не используются. Отмена выбора файла не меняет
состояние. Эта рабочая папка предназначена только для браузерной версии.

## Как расширять

1. Новый инструмент: добавить стабильный ID в DrumKit, MIDI metadata, семейство,
   голос, glyph, допустимые артикуляции и позицию StaffRhythm; проверить синтез/импорт.
2. Новый размер: сначала тест длины и пульса, затем preset; произвольные tuplet-
   группы потребуют модели групп, а не только нового label. `BeamDirective`
   управляет только рёбрами соседних нот и не моделирует произвольные tuplets.
3. Новая длительность: проверить целочисленный PPQ, snapping, StaffToken, renderer,
   импортный квант и аудио. Добавление только пункта меню недостаточно.
4. Новый экспорт: отделить codec от UI и явно обработать отмену, ограничения
   размера и ошибку скачивания. PDF export уже реализован в
   `lib/features/projects/presentation/score_pdf_export.dart`.
5. Облачная синхронизация: выделить repository, определить конфликты и версии
   записей. Не передавать весь EditorState в облако.
6. Сэмплы: заменить голосовой синтез, сохранив sample-index scheduling. Проверить
   лицензии, уровни, choking и поведение на границе loop.

## Дизайн и комментарии

Все интерактивные компоненты используют Dark Studio tokens; новый цвет должен
появляться в StudioPalette, а не в случайном widget. Белая экспортная палитра —
осознанное исключение для печатаемого изображения. Inter и Bravura поставляются
с OFL-лицензиями. `///` описывает API-контракты, `//` — причины решений.
Не комментируйте вручную generated-код и не добавляйте комментарий к каждому
очевидному присваиванию. Комментарий с устаревшим обещанием хуже отсутствующего.
