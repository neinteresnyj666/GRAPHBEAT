# План развития барабанной нотации

Актуально на 13 ноября 2026. Документ основан на текущем браузерном проекте,
коде и референсах drum key, расширенного набора инструментов и grace-note
нотации. План отражает фактические ограничения; визуальный символ сам по себе
не считается музыкальной реализацией.

## A. Текущая архитектура

### Музыкальные данные

- `DrumPattern` (`lib/features/editor/domain/entities/pattern.dart`) содержит
  такты, темповые участки, kit, микшер, пользовательские WAV и варианты.
- `Measure` задаёт метр, заметку преподавателя и список `DrumNote`.
- `DrumNote` хранит instrument ID, compatibility onset `tick`/`durationTicks`,
  точные `MusicalPosition? exactPosition`/`exactDuration`, velocity,
  `NoteArticulation`, `BeamDirective`, комментарий, отдельный `DrumTechnique`,
  связанный `GraceGroup` и измеренный `RollSpec`.
- `DrumKit` и `DrumInstrument` в `instrument.dart` задают семейство, голос,
  MIDI drum pitch, головку, допустимые артикуляции и техники.
- `NoteArticulation` сейчас отвечает за динамический/штриховой слой
  normal/accent/ghost/open. `DrumTechnique` не объединяет эти варианты в
  комбинированный enum.

### Время и отображение

- `MusicalTime.ppq = 960`, четверть = 960 ticks. Legacy projections остаются
  целыми; JSON v14 допускает точные рациональные позиции/длительности.
- `GridSubdivision`, `RhythmCalculator` и `NotationGeometry` определяют ввод и
  snapping в step sequencer. Сетка не является источником нотной длительности.
- `StaffRhythm` в `lib/features/editor/domain/services/staff_rhythm.dart`
  преобразует исходные события в `StaffToken`; `StaffPainter`,
  `NotationPainter` и glyph painters рисуют стан и step sequencer. Общий
  `StaffRhythm.beamPlan` выдаёт одинаковые beam links экрану и PDF.
- Автогруппировка рёбер и эвристическое распознавание триолей находятся в
  `StaffRhythm`; `BeamDirective` хранится у ноты и управляет её исходящим
  ребром. Координаты линий и часть столкновений головок пока рассчитываются
  независимо каждым renderer.

### Звук, сохранение, редактирование

- Web Audio использует lookahead scheduler (`web_audio_engine.dart`); WAV export
  синтезирует ту же партию через `PatternAudio` и cached `DrumSamples`.
- SQLite — Drift (`project_database.dart`), текущая схема v21. `.ost` JSON v15
  обрабатывается `PatternCodec`; техники, grace groups и measured/free-density rolls
  сохраняются в нотах и вариациях; flat tuplet groups сохраняются в тактах и
  вариантах, редактируются в контроллере и учитываются при экранной/PDF
  гравировке. Группа задаёт equal-slot или preserve-member duration policy;
  старые проекты без поля читаются как equal-slot. Playback/WAV планируют их
  ноты по точному времени самих событий.
- `EditorController` обеспечивает immutable edits, undo/redo и групповое
  изменение выделенных нот. Контекстное меню `note_context_menu.dart` уже
  использует этот путь.
- MIDI input есть в диктанте, но MIDI file import/export для проектов нет.

## B. Ограничения, подтверждённые кодом

1. Legacy `tick` и `durationTicks` — `int`; `MusicalPosition` встроен в
   `DrumNote`, валидируется в `Measure`, сохраняется в JSON v15 и SQLite v21.
   WebAudio/WAV используют дробный tick до финального sample rounding.
   Экранный onset и PDF позиционируют ноты по точному времени, ввод по сетке
   остаётся целочисленным. Loop transport принимает целые границы, округляя
   exclusive end наружу только при передаче в API; точный cutoff WebAudio
   сохраняет дробную границу. Exact hit testing и часть spelling/rest duration
   всё ещё используют integer projections; clipboard сохраняет rational onset,
   duration и tuplet structure.
2. Есть два потребителя нотной гравировки: экран и PDF. Если один отдельно
   вычисляет beams, rests или tuplet brackets, результаты разойдутся.
3. Явные tuplets и эвристические триоли сосуществуют. `TupletGroup` хранит X:Y,
   exact start, базовую единицу, members, beam policy и duration policy;
   пользователь может создать, отредактировать ratio или снять группу. Новый
   preserve-member режим сохраняет индивидуальные длительности при переносе
   атак на tuplet slots. Nested tuplets пока нет; несколько разных значений
   нот в одном одновременном аккорде ограничены текущей моделью `StaffToken`,
   задающей одно значение длительности для одной позиции голоса.
4. Связанный `GraceGroup` уже относится к principal и хранит grace hits разных
   инструментов; пока нет самостоятельного редактирования связи и настраиваемого
   grace-count для каждого типа.
5. `RollSpec` хранит вид, ведущую руку и режим measured/free-density на одной
   ноте. Measured rolls делят длительность на заданное число ударов;
   free-density rolls повторяются с заданной скоростью на четверть. Roll spans
   и sticking-последовательности для групп нот пока отсутствуют. Индивидуальная
   метка R/L на отдельной ноте реализована.
6. Временные sample assets добавлены для новых техник и buzz roll; их следует
   заменить production-записями, сохранив sample-key mapping.
7. Совместимые `tick`/`durationTicks` остаются integer projections. Tuplet
   onset/duration, экранный loop cutoff и tuplet mass-drag используют rational
   exact time. Loop transport переводит границы в integer ticks на API-границе;
   hit testing и некоторые правила spelling ещё требуют миграции.
8. Перекрытие длительностей одного инструмента импорт отклоняет. Легаси кодеки
   и миграции должны оставаться backward compatible.

## C. Предлагаемая архитектура

### Разделить четыре понятия

1. **Удар**: инструмент, точное музыкальное время, длительность, velocity.
2. **Динамика/артикуляция**: accent, ghost, open/closed и динамические знаки.
3. **Игровая техника**: side-stick, rimshot, dead stroke, half-open, choke.
4. **Ритмическая структура**: tuplet group, roll span, grace relation, sticking.

Не кодировать комбинации этих измерений в одном enum. Все редакторы, audio,
MIDI/WAV и PDF должны читать одну музыкальную модель.

### Точная временная позиция — основа уже внедрена

`MusicalPosition` хранит сокращаемую рациональную позицию в legacy PPQ ticks.
Старые `tick` остаются совместимой целочисленной проекцией. Модель, JSON v15
и SQLite schema v21 сохраняют точные onset/duration и группы. WebAudio/WAV
вычисляют время по rational onset и округляют только при переводе в sample
index. Точные loop cutoff, массовое перемещение и clipboard tuplet-групп
внедрены; далее нужно перенести точное время в hit testing и оставшиеся
spelling-потребители.

Миграционный контракт: старые ноты имеют знаменатель 1 в целых ticks и
читаются без изменения времени. Новый формат сохраняет exact rational onset и
duration, а старые версии по-прежнему экспортируются/импортируются через
явную совместимость. UI snap преобразует pointer к выбранной сетке, но не
меняет уже созданные exact positions.

### Музыкальные группы

- `TupletGroup`: стабильный ID, абсолютный start/end, actual count X, normal
  count Y, normal unit, nested parent/group reference (зарезервировать только
  если будет реализовано), редакционный beam policy. Участники — event IDs,
  не вычисляемые ближайшие ноты.
- `GraceRelation`: principal event ID и упорядоченный список grace events;
  тип flam/drag/ruff, steal policy (из основной длительности или перед долей),
  маленькая доля длительности и source instrument каждого удара. Визуальный
  масштаб grace-note не должен менять playback timing.
- `RollSpan`: start/end, техника single/double/buzz, stroke count или density,
  sticking policy и список/генератор ударов. Явно различать measured roll
  (фиксированный темп/число ударов) и unmeasured roll (длительность без
  обязательного точного count).
- Новые сущности идентифицируют связи стабильно для undo, copy, delete,
  measure move, variations и экспорта. Нельзя привязывать семантику только к
  экранным токенам.

## D. UX и музыкальная семантика

### Принципы ввода

- Обычный одиночный hit остаётся быстрым: тот же click/double-click workflow,
  сетка, клавиши, drag, multi-select и контекстные меню.
- Сложные команды доступны при выделении через существующую панель группировки
  или контекстное меню. Новые команды появляются только если selection
  подходит; недопустимые сочетания объясняются короткой подсказкой.
- Для связанного flam/drag: выбрать основной hit, выбрать `Add grace`, затем
  задать инструмент/тип; программа создаёт grace events и связь без
  конкурирующего onset на главной позиции. Поддержать same-instrument и
  cross-instrument grace. Drag — две малые ноты, ruff — заданное пользователем
  число.
- Для tuplets: выделить события одного такта, открыть grouping palette, задать
  X:Y и базовую длительность; атаки распределяются по слотам, пустые позиции
  остаются паузами. Опция Preserve selected note lengths оставляет исходные
  значения нот и сохраняет их в score/PDF. Контекст участника позволяет
  изменить группу или снять группировку. Перед подтверждением пока показывается
  формула, не графический preview; изменение числа слотов отклоняется, если
  события конфликтуют.
- Редактирование группы меняет её участников, границы и exact positions
  транзакционно; delete group удаляет структуру, а не скрыто удаляет удары без
  явного выбора пользователя.
- Rolls создаются на диапазоне или длинном выбранном hit; простой шаблон
  доступен из меню, детали (count/sticking/open vs buzz) — в компактном panel.

### Нотация по референсам

- Drum key должен задаваться таблицей instrument→notehead/position, а не
  дублироваться в painter switch. Cross-stick, open/closed hats, cymbal и
  percussion glyphs должны следовать drum-key mapping проекта; пользовательские
  mappings — отдельная будущая функция.
- Grace notes выводятся уменьшенными, до principal, с короткой связующей
  косой/линией по drum-notation conventions (референс третьего изображения).
  Групповой stem/beam и principal должны сохранять читаемость на плотных тактах.
- Tuplet bracket охватывает только реальные участники группы; цифра X по
  горизонтали и вертикали центрирована над/под своей скобкой. Паузы и соседние
  события вне группы не включаются в границы.
- Rolls получают tremolo slashes / measured stroke notation согласно типу;
  не рисовать число ударов, если оно не задано или не подразумевается выбранным
  measured mode.
- PDF и экран используют один layout результат (engraving model), различается
  только surface/scale/colors. Чёрно-белая печать не зависит от glow/selection.

### Техники

| Техника | Смысл / данные | Стан и сетка | Playback / ввод |
| --- | --- | --- | --- |
| Accent, ghost | Динамика: velocity и articulation | существующие знаки | отдельные snare/hat samples при наличии, иначе velocity |
| Open/closed/half-open hat | состояние тарелок во времени, half-open — technique, pedal отдельный instrument | circle-cross / project drum key | sample + choke следующими закрытыми/pedal ударами |
| Side-stick, rimshot | альтернативное место удара snare | стандартный проектный glyph/annotation; различать семантику | отдельные samples желательны; MIDI pitch mapping где standard |
| Dead stroke | короткое приглушённое касание | короткая метка у ноты только если это стиль записи проекта | короткая envelope, не округлять длительность музыкального события |
| Choked cymbal | прекращённое звучание тарелки | choke mark возле cymbal hit | остановить tail на точном tick или длительности техники |
| Flam, drag, ruff | один principal плюс связанные grace hits | малые ноты и связь до основного удара | разнести grace onsets до principal с заданным steal policy |
| Single/double/buzz roll | серия strokes/отскоков на диапазоне | beam/tremolo marks и при необходимости count | отдельные triggers по точному времени; buzz может быть sample/roll synthesis |
| Sticking R/L/RL | исполнение рукой, не новая высота | R/L над/под нотами, групповое применение | не меняет drum pitch; может влиять на MIDI hand metadata |

Референсы задают визуальный язык, но часть drum-key символов зависит от
издательства/ансамбля. До пользовательской таблицы mapping значения по
умолчанию нужно документировать и не считать универсальным стандартом.

## E. Порядок реализации

| Этап / приоритет | Изменения и основные файлы | Зависимости | Риски и проверка |
| --- | --- | --- | --- |
| 0. Техника, grace groups, measured rolls и базовая R/L / P0 (основа реализована) | `note.dart`, `instrument.dart`, controller, context menu, painters, PDF, playback, codec, Drift migrations, temporary WAV | — | JSON v15 / schema v21; sticking сохраняется/редактируется и печатается, но отсутствует roll-span и полноценное назначение последовательности рук; нужна ручная браузерная музыкальная проверка |
| 1. Общий engraving snapshot / P0 (частично) | `StaffRhythm.engraved` выдаёт общий immutable `StaffToken`-поток, `StaffRhythm.beamPlan` — общие beam connections; далее вынести notehead collision и единый layout snapshot для tuplet/rest geometry | этап 0 | screen/PDF совместно используют tokens и beams, но координаты, collision и часть tuplet layout пока рассчитываются отдельно; нужны golden/render проверки |
| 2. MusicalPosition / P0 (модель и persistence готовы) | `musical_position.dart`, `DrumNote`, Measure validation, JSON v15, Drift schema v21, variations | этап 1 | точная арифметика, JSON/SQLite round-trip и migrations покрыты; некоторые loop, selection, engraving и drag операции ещё используют projections |
| 3. Временная интеграция / P0 (частично) | grid snapping, selection/loop, StaffRhythm, scheduler, PatternAudio, edit/undo | этап 2 | Exact note end проходит из engraving в staff selection и loop bounds; WebAudio исключает событие на точной exclusive-границе. Integer transport округляет loop end наружу, sample renderer переводит рациональное время только на границе PCM. Fractional tuplet mass-drag сохраняет точный сдвиг; остаётся ручная браузерная проверка темпа, loop и аудио для отношений X:Y |
| 4. Flat TupletGroup / P1 (модель, сохранение, create/edit/remove и базовая гравировка готовы) | `TupletGroup`, `Measure`, variations, JSON/DB, grouping palette, контекстное меню, screen/PDF layout | этапы 2–3 | группа валидирует слоты, members, границы и overlap; edit/remove идут как одна операция Undo/Redo. Проверить visual collision, пустые слоты и редакторский сценарий через браузер |
| 5. Flam/drag/ruff / P1 (основной сценарий реализован) | `GraceGroup`, контекстные действия, compact notation, scheduler offsets, linked edits | текущая модель ticks | проверить move/delete principal, loop edges и смешанные articulations; count группы пока следует типу группы |
| 6. Rolls / P2 (measured и free-density на ноте реализованы) | `RollSpec`, renderers, audio, context actions, settings dialog, temporary WAV | текущая модель ticks | Count/rate, type (single/double/triple/buzz) и ведущая рука настраиваются; проверить плотность и взаимодействие с choke; roll spans и sticking sequence остаются будущими задачами |
| 7. Tuplet extensions / P2 (mixed member duration, group drag/resize и dialog slot preview реализованы) | далее nested tuplets; добавить раздельное отображение одновременных разных длительностей и preview непосредственно в score | этап 4 | перенос участника двигает все события и начало группы одним Undo; ratio/base-value edit переставляет участников целиком. Старые проекты читаются как equal-slot; screen/PDF используют общий StaffRhythm duration policy. Одна позиция голоса пока не может изображать одновременно несколько разных длительностей |
| 8. Round-trip & exports / P1 | JSON, Drift, `.osttask`, variations, PDF and future MIDI; upgrade old data | этапы 2–7 | old fixture corpus, print layout snapshots, audio/render parity |
| 9. QA / P0 throughout | domain, codec/migration, controller, web audio, widget and visual browser checks | every stage | no stage merges with unresolved timing/compatibility defects |

### Сравнение временных решений

- **Увеличить PPQ**: проще сохранить integer ticks, но широкая миграция,
  меняющая все tick constants, файлы, sample scheduling, loops и старые проекты.
- **Рациональные позиции**: точны для любого X:Y и локальны в музыкальной
  модели, но требуют упорядочивания, дробной арифметики и migration всех
  потребителей.
- **Только увеличить квант, например LCM популярных групп**: дешевле, если
  ограничить tuplets конечным списком, но не поддержит произвольный 11:8 или
  пользовательские отношения без нового увеличения PPQ.

Рекомендация: рациональное точное время как музыкальный authority и integer
sample index только на границе аудиорендера. Старые 960-PPQ ticks остаются
совместимым способом чтения/вывода на время миграции.

## F. Приоритеты

- **P0** — техники с совместимостью данных; один engraving result для экрана и
  печати; точная временная модель; сохранение старых проектов; tests аудио и loop.
- **P1** — основные flam/drag и flat tuplets; редактор групп; корретное
  отображение/сохранение/воспроизведение.
- **P2** — custom ratios, rolls, sticking, advanced tuplets; миграция и export.
- **P3** — nested tuplets, MIDI file round-trip, пользовательский drum key,
  специализированные samples/synthesis и студийные печатные настройки.

## G. Долг и риски

1. Сохранять общие tokens/beam rules для staff и PDF; вынести immutable
   engraving result для collision geometry и tuplet layout до новых symbols.
2. Не округлять rational time в `tick` до планировщика/loop calculation;
   `tick`/`durationTicks` остаются compatibility projection. Текущие форматы —
   JSON v15 и SQLite schema v21.
3. Version bump + backward defaults нужны и для `.ost`, и для schema; генерировать
   `project_database.g.dart`, не редактировать его вручную.
4. Sample fallback должен быть явным и тестируемым; не обещать rimshot/side-stick
   тембр при использовании обычного snare WAV.
5. Отображение нотных головок из референсов зависит от выбранной drum key;
   нужен единый mapping и проверки PDF/экран.
6. Затрагиваются undo, clipboard, variations, duplicate measure, task packages,
   loop end calculation и диктантные snapshots; каждое преобразование должно
   сохранять новые структуры.

## H. Критерии готовности

- Старые сохранённые JSON/SQLite проекты открываются без потери нот и настроек;
  новые техники проходят круг save→load и undo→redo.
- Для каждой техники UI показывает только совместимые операции, renderer не
  накладывает символы друг на друга, звук соответствует заявленному режиму.
- Tuplet X:Y сохраняет exact beat span; equal-slot и preserve-member policy
  переживают JSON/SQLite round-trip и Undo/Redo; screen/PDF берут длительность
  из одной StaffRhythm модели. Проверить позиции в grid, playback, loop, WAV и
  PDF без накопления округления.
- Grace notes остаются связанными с principal при перемещении, копировании,
  редактировании и удалении; audio onset следует задокументированной steal
  policy.
- Roll count/density и sticking сохраняются, отображаются, звучат, переживают
  экспорт и имеют явное measured/unmeasured значение.
- Экранный нотный стан и PDF имеют одинаковые ноты, beams, rests, tuplets и
  техники при любой странице/масштабе; печатная версия остаётся векторной.
- Проверки включают Dart analyze, domain/property tests, JSON fixtures v1–current,
  миграции SQLite до текущей, controller undo/edit tests, Web Audio/WAV onset
  tests, widget tests в Chrome и визуальную сверку браузерного build.

## Текущий статус и следующий шаг

Flat tuplets уже можно создать из выделения, отредактировать через контекстное
меню и снять без удаления нот; перетаскивание любого участника переносит всю
группу, а изменение отношения/базовой длительности перестраивает все её ноты.
Диалог показывает обновляемые слоты до применения. Exact X:Y сохраняются в JSON/SQLite и вариантах,
используются в экранной/PDF записи и звучат на дробных позициях. Участники могут
сохранять собственные длительности; `Auto` / `Join` / `Separate` управляют
группировкой рёбер. Exact конец written note теперь передаётся от engraving до
loop range без раннего округления; WebAudio фильтрует событие при onset `>=`
точной exclusive-границы, transport округляет loop end наружу. Любой
drag участника explicit tuplet атомарно перемещает все события группы и её
начало с рациональным смещением; тест 7:4 проверяет дробный anchor, групповой
сдвиг, Undo и сохранение слотов. Изменение X:Y/span также работает с exact
позициями и длительностями. Следующий P0 шаг — браузерная проверка реального
WebAudio для нескольких дробных X:Y и темпов; WAV тест уже проверяет дробный
onset. Далее остаются exact hit testing/spelling, nested tuplets,
roll spans, групповые sticking sequences, многоголосная гравировка и MIDI file
round-trip.
Flam/drag/ruff, measured и free-density rolls доступны как связанные
события/техники; полного диапазонного roll model пока нет.
