# Форматы файлов и обмен

## Файл проекта Ostinato (.ost)

Это пользовательский формат для переноса и обмена партией. Файл содержит
UTF-8 JSON текущей версии проекта (JSON v23; описание прежних версий ниже) с расширением `.ost`:
сохраняются название, BPM, темповые участки, размер каждого такта, сетка,
состав и порядок инструментальных дорожек (включая пустые), позиции и
длительности нот, артикуляции и игровые техники, группировка рёбер, названия секций, заметки
преподавателя к тактам и отдельным нотам, настройки
микшера инструментов и вложенные WAV-сэмплы дорожек.
Импорт `.ost` создаёт отдельный проект; локальные ID и состояние интерфейса
не переносятся. Старые файлы `.json` продолжают импортироваться.

Встроенные сэмплы доступны в приложении. Выбранные пользователем WAV-файлы
вкладываются в проект и переносятся вместе с ним; локальные пути не сохраняются.

## JSON v14

Импорт/экспорт реализован в `PatternCodec`. UTF-8, объект верхнего уровня:

```json
{
  "version": 15,
  "ppq": 960,
  "name": "Example",
  "tempo": 90,
  "grid": "sixteenth",
  "kit": ["hi-hat", "snare", "kick", "cowbell"],
  "mix": {
    "kick": {"gain": 0.9, "accentGain": 1.1, "muted": false, "solo": false}
  },
  "samples": {
    "kick": {"name": "kick-tight.wav", "wav": "<base64 RIFF/WAVE PCM>"}
  },
  "tempoRegions": [
    {"startTick": 1920, "endTick": 3840, "bpm": 120}
  ],
  "measures": [
    {
      "numerator": 4,
      "denominator": 4,
      "sectionName": "Verse",
      "teacherNote": "Keep the hi-hat relaxed.",
      "notes": [
        {"instrument": "kick", "tick": 0, "duration": 480, "velocity": 96, "articulation": "normal", "technique": "standard", "beamDirective": "automatic", "teacherComment": "Relax the bass drum here."},
        {"instrument": "snare", "tick": 960, "duration": 240, "velocity": 42, "articulation": "ghost", "technique": "standard", "beamDirective": "automatic"}
      ]
    }
  ],
  "activeVariationIndex": 1,
  "variations": [
    {
      "name": "Main",
      "measures": [
        {"notes": [{"instrument": "kick", "tick": 0, "duration": 480, "velocity": 96, "articulation": "normal", "technique": "standard", "beamDirective": "automatic"}]}
      ]
    },
    {
      "name": "Variation 2",
      "measures": [
        {"notes": [
          {"instrument": "kick", "tick": 0, "duration": 480, "velocity": 96, "articulation": "normal", "technique": "standard", "beamDirective": "automatic", "teacherComment": "Relax the bass drum here."},
          {"instrument": "snare", "tick": 960, "duration": 240, "velocity": 42, "articulation": "ghost", "technique": "standard", "beamDirective": "automatic"}
        ]}
      ]
    }
  ]
}
```

Each variation's `measures` array aligns by index with the top-level `measures`
array and stores only its note events. The top-level measures represent the
active variation and must match the corresponding variation snapshot. Variants
share measure count/order, time signatures, sections, tempo, kit, mix and samples;
only their notes and beam directives differ. `activeVariationIndex` is null when
there are no variations. Names are unique, trimmed, and 1–32 characters.

Порядок measures — порядок проигрывания. Tick ноты отсчитывается от начала её
такта. Duration — нотная длительность, а не длина звукового файла/сэмпла.
Инструменты звучат одновременно, если onset совпадает. Notes не обязаны быть
отсортированы; дубликаты одного instrument/tick запрещены.

Необязательное `sectionName` задаёт название секции для такта (до 32 символов).
Соседние такты с одинаковым названием образуют одну секцию. Пустое или
отсутствующее значение означает, что секция не назначена.

Необязательное `teacherNote` хранит заметку преподавателя к одному такту
(до 1000 символов). Пустая заметка считается отсутствующей.

Необязательное `teacherComment` хранит заметку преподавателя к одной ноте
(до 1000 символов). Пустая заметка считается отсутствующей; комментарий не
меняет звук или нотную запись.

Необязательное `technique` задаёт игровой приём отдельно от `articulation`:
`standard`, `sideStick`, `rimshot`, `halfOpen`, `choked`.
Отсутствующее поле (в том числе во всех старых версиях) означает `standard`.
Импорт отклоняет сочетание приёма и инструмента, если инструмент его не
поддерживает. Динамика (`normal`, `accent`, `ghost`) остаётся независимой и
сочетается с техникой. Для note events в вариациях действует то же правило.

Необязательный `mix` задаёт настройки дорожек. Дорожка без записи настройки
использует значения по умолчанию: gain 1, accentGain 1, muted false, solo false.
Оба коэффициента принимаются в диапазоне 0–1.5. Mute и solo влияют только на
воспроизведение; они не удаляют ноты и не меняют нотацию. Необязательный
`samples` сопоставляет ID инструмента с именем файла и base64-данными WAV.
Поддерживается PCM RIFF/WAVE, до 2 MiB на дорожку и до 8 MiB исходных WAV на
проект. Некорректные или слишком большие файлы отклоняются при выборе и импорте.
Пользовательский сэмпл заменяет звук соответствующей дорожки; удаление override
возвращает встроенный звук. Проект не сохраняет файловые пути и не загружает URL.

`tempo` задаёт основной темп проекта до первой метки. Необязательный
`tempoRegions` содержит темповые метки в абсолютных тиках от начала партитуры.
Каждая метка действует с `startTick` до следующей метки; `endTick` хранит конец
текущего участка партитуры. Метки не могут перекрываться и должны находиться
внутри проекта. BPM показывается только при фактической смене; новый такт,
добавленный в конец, наследует последний темп. Старые файлы без `tempoRegions`
используют постоянный `tempo`.

### Проверка импорта

| Поле / предел | Правило |
| --- | --- |
| Размер файла | UI проверяет ≤12 000 000 bytes перед чтением; codec ограничивает длину строки |
| version | Integer 1–14; current export is v14 with exact rational timing. |
| ppq | Ровно integer 960; автоматического пересчёта другого PPQ нет |
| name | String, trim, 1–120 символов |
| tempo | Integer 30–300 |
| grid | Необязательный enum `GridSubdivision`; если поля нет, используется `sixteenth` |
| kit | Для v2+ обязателен: непустой упорядоченный список уникальных ID `DrumKit`; должен включать инструменты главных и grace-нот. В v1 отсутствует и восстанавливается |
| sectionName | Для v3+ необязательная строка до 32 символов; в v1/v2 отсутствует |
| teacherNote | Для v7+ необязательная строка до 1000 символов; в v1–v6 отсутствует |
| teacherComment | Для v8+ необязательная строка до 1000 символов в событии ноты; в v1–v7 отсутствует |
| technique | Для v9+ необязательная игровая техника; отсутствие означает `standard`; всегда проверяется по инструменту |
| graceGroup | Для v10+ необязательная связь grace hits с principal: `kind` — flam/drag, упорядоченный список инструментов, задержек в тиках, velocity, articulation и technique; у grace hit допускается `sticking`, у группы — `gainScale` (0–2). Отсутствие `gainScale` сохраняет динамику редактора |
| roll | Ролл `{kind, slashes, expanded, lead, writtenDuration?, sourcePair?}`: для `kind=doubleStroke` каждый штрих удваивает скорость относительно записанной длительности (для четверти и длиннее — от восьмых), предел — записанные 1/64; `writtenDuration` сохраняет базовую длительность и масштаб триоли; `expanded` меняет только представление. `kind=buzz` задаёт отдельные затухающие неметрические отскоки и глиф Bravura E22A. Старый `strokeCount` не поддерживается |
| sticking | Для v13+ необязательная нотационная аппликатура `right`/`left`; не влияет на playback; старые версии читаются как без маркировки |
| exactPosition / exactDuration | Для v14+ необязательные сокращённые дроби `{numerator, denominator}` в PPQ ticks; записываются только когда позиция или длительность не целая. `tick`/`duration` остаются ближайшими integer projections для совместимости; importer проверяет их согласованность. Для v1–v13 отсутствуют |

| mix | Для v4+ необязательная карта по ID `DrumKit`; коэффициенты gain/accentGain 0–1.5, muted/solo boolean |
| samples | Для v5+ необязательная карта ID `DrumKit` → имя и base64 WAV; файл должен декодироваться как PCM RIFF/WAVE |
| variations | Для v6+ обязателен список до 16 уникально названных вариантов; у каждого массив measures той же длины, что основной, со списком notes каждого такта |
| activeVariationIndex | Для v6+ null без вариантов или целый индекс варианта; его ноты должны совпадать с основными `measures` |
| tempoRegions | Необязательный список `{startTick, endTick, bpm}`; абсолютные тики, упорядоченные участки внутри проекта, BPM 30–300 |
| measures | Непустой список, не больше 256 |
| numerator | Integer 1–32 |
| denominator | 1, 2, 4, 8, 16, 32 |
| notes | Список, до 4096 событий на такт |
| instrument | Известный DrumKit ID |
| tick | Integer ≥0, меньше длины такта; для v1–v13 кратен 40. В v14+ при наличии `exactPosition` это ближайший целый projection |
| duration | Integer >0; для v1–v13 кратен 40. В v14+ при наличии `exactDuration` это ближайший целый projection; точный end не выходит за такт |
| velocity | Integer 1–127 |
| articulation | normal, accent, ghost, open, footSplash; дополнительно допустима для инструмента. `footSplash` поддерживается только `pedal-hi-hat` |
| technique | v9+: standard, sideStick, rimshot, halfOpen, choked; дополнительно допустима для инструмента |
| graceGroup | v10+: текущая активная группа — flam, до 8 grace hits с уникальными ID и задержками; старые drag/ruff игнорируются |
| roll | Допустим для всех инструментов; `slashes` от 1 до 3. Начала повторений строго внутри длительности исходной ноты; число повторений вычисляется, не сохраняется |
| beamDirective | Необязательный enum: automatic, connect, breakBeam, breakSecondary; отсутствие означает automatic |
| Совпадение onset | Нельзя два события одного инструмента в один tick |
| Перекрытие | Следующий onset одного инструмента не может быть раньше предыдущего endTick |

Доступные instrument ID: `hi-hat`, `closed-hi-hat`, `open-hi-hat`,
`pedal-hi-hat`, `snare`, `kick`, `high-tom`, `mid-tom`, `low-tom`,
`crash`, `ride`, `ride-bell`, `china`, `splash`, `stack`, `cowbell`.

Некорректное обязательное поле, тип, значение, артикуляция или структура дают
FormatException. Текущая партия не заменяется до успешного завершения decode.
Дополнительные неизвестные поля не используются. Числовые поля должны быть
целыми JSON-числами: 90.5 вместо tempo недопустимо.

### Идентификаторы и версии

JSON намеренно не содержит ID базы, created/modified timestamps, history,
selection, zoom или visible rows. Настройка сетки ввода сохраняется как часть
проекта. Импорт создаёт новые project/measure/note ID
и текущие даты; варианты также получают новые внутренние ID. Поэтому импорт своего же файла создаёт самостоятельную копию,
а не обновляет старую запись. После импорта нужен Save.

Необязательные additive-поля должны иметь безопасное значение по умолчанию для
старых файлов. Несовместимые изменения формата требуют увеличить `version` и
добавить явную миграцию decode. Экспорт создаёт JSON v14; импорт поддерживает
v1–v14. Exact-time поля поддерживаются с v14.
Старые версии без `technique`, `graceGroup`, `roll` и `sticking` получают безопасные значения по умолчанию.
Старый v1 без `kit` восстанавливает стандартные дорожки и добавляет
любые инструменты из нот. JSON v1 при экспорте включал `beamDirective`; импорт
v1 без этого поля восстанавливает automatic.
Не интерпретируйте незнакомую версию как v1. PPQ — часть контракта, не cosmetic
metadata. Пример для тестирования лежит в `docs/examples/basic-groove.json`.

## Файл задания преподавателя (.osttask)

`.osttask` — переносимый JSON-файл с `format: ostinato-assignment`, версией
пакета, названием и инструкциями, датами создания/срока, диапазоном тактов
(нумерация с 1) и вложенным полным проектом `.ost`. Импорт проверяет формат,
длины текста, даты и границы диапазона, открывает проект и выделяет заданный
диапазон как луп. Файл передаётся преподавателю или ученику обычным способом
вне приложения. Облачной отправки, аккаунтов и серверного статуса заданий пока
нет.

## WAV

RIFF/WAVE, формат PCM (code 1), один канал, 48000 samples/s,
16 bit signed little-endian. Заголовок 44 bytes. Размер audio data рассчитывается по длительности каждого участка с учётом
его локального BPM; без `tempoRegions` используется формула
`round(totalTicks * 60 * 48000 / (tempo * 960)) * 2`.

Каждый onset округляется к абсолютному sample index, поэтому ошибка округления
не накапливается по последовательным ударам. Хвосты ударных, выходящие за конец
партии, обрезаются. На стыке повтора затухание не переносится в следующий буфер.
WAV export не включает метроном; Play может включать его по переключателю.
Рендер более 10 минут возвращает ошибку до выделения большого PCM-буфера.

## PNG

Белый фон, чёрная нотная запись, заголовок с именем и BPM. Используется
StaffPainter, а не screenshot браузерного интерфейса. Выделение/курсор не
экспортируются. Одна горизонтальная система, максимум 16000 px шириной;
если предел превышен, экспорт выдаёт сообщение. PNG — изображение, не MusicXML.

## PDF

Экспорт строит векторную SVG-графику партитуры и помещает её в PDF. Контуры
Bravura/Inter включены как path, поэтому просмотр и печать не зависят от наличия
этих шрифтов в системе; ноты масштабируются без растрирования. Документ содержит
одну горизонтальную систему полной ширины партитуры и поля, вычисленные по её
геометрии. Это графический экспорт, не MusicXML и не MIDI.

## Имена и отмена

Имя файла получается из имени проекта: неподходящие символы удаляются,
пробелы заменяются подчёркиваниями, затем добавляется расширение. В браузере
file selector запускает скачивание. Отмена не изменяет музыку и не считается
успешной записью. Эта рабочая папка предназначена только для браузерной версии.

## Нотация и параметры модификаторов в JSON v20

Версия 18 добавляет в каждый такт объект `notation`, независимый от `grid`:

```json
"notation": {
  "beatGroups": [2, 3, 2],
  "detectTuplets": true,
  "tuplets": [
    {"start": {"numerator": 0, "denominator": 1}, "baseDuration": 480}
  ]
}
```

`beatGroups` задаёт длины групп в единицах знаменателя размера. Пустой массив
выбирает стандартную группировку размера. Сумма пользовательских групп должна
совпадать с числителем. `tuplets` хранит явно заданные группы 3:2: три значения
`baseDuration` занимают время двух; `start` задаётся точной позицией в тиках.
Группы не пересекаются и не выходят за такт. Автоматическое распознавание можно
отключить отдельно от явных групп. Настройки доступны в меню такта → Notation
settings, а в режиме редактора — в диалоге размера → Notation.

Файлы v1–v17 открываются с автоматическими настройками нотации; события,
длительности, техники и ручные параметры не переписываются. JSON v19 сохраняет
идентификатор группы динамического контура и исходную velocity до контура/акцента,
чтобы повторное нажатие могло снять модификатор. JSON v20 сохраняет также
исходную артикуляцию до временного accent/ghost-модификатора. SQLite schema 28–29
добавляет nullable-поля к `Hits`; проекты старых версий читаются с прежним
поведением. Эти поля входят в Undo/Redo и копирование, вставку и дублирование.

## Ручные штиля Linear в JSON v21

Поле ноты `linearStemDirection` необязательное, значения: `automatic`, `up`, `down`.
Оно применяется только в Linear и сохраняется также у нот вариаций. Отсутствие поля
оставляет прежнее поведение `stemDirection`; явное `automatic` отменяет ручное
направление для Linear-колонки. Старое поле не переписывается, поэтому отображение
Hands/feet и Drums/cymbals сохраняется. Ручное направление не меняет длительности,
паузы, триоли и музыкальные события. Для локальной библиотеки используется nullable
колонка `hits.linear_stem_direction`, SQLite schema 30; при миграции старые записи
получают NULL. Импорт версий 1–20 остаётся совместимым.
## JSON v22 / SQLite schema 31: rhythmic editing

Notes may include `tieToNext: true`; its default is false. A tie is effective only
when the next same-instrument attack is contiguous with the exact stored end.
Invalid stale flags do not suppress playback. SQLite adds a default-false
`hits.tie_to_next` column; variation JSON carries the same field.

Measure notation settings may include a nullable `tripletFeel` marker:
`none`, `triplet8th`, `triplet16th`, `dotted8th`, `dotted16th`,
`scottish8th`, `scottish16th`. Missing inherits the previous measure's marker;
before the first marker, playback is straight. This does not change event ticks.
Tuplet hints optionally include an `instruments` list; an empty or missing list
retains legacy measure-wide interpretation. The explicit triplet command writes
real converted timing and scoped hints, independently of the editing grid.


## JSON v23 — обратимая пара форшлага

`graceGroup.pair` хранит две исходные обычные ноты (`first`, `second`) и флаг
`reversed`. В самом такте находится только основной удар, а единственный `hits`
задаёт реальный форшлаг за 60 тиков до него. Повторное нажатие меняет инструменты
местами в том же ритмическом слоте; следующее восстанавливает оба исходных события.
В снимках сохраняются исходные позиции, длительности, ручные параметры и динамика.
Локальные ID в `.ost` не экспортируются; при импорте создаются независимые ID.
SQLite сохраняет снимки в существующей JSON-колонке форшлагов без изменения схемы.
Файлы v1–v22 продолжают читаться; отсутствие `pair` означает обычный форшлаг.

Новая пара форшлага создаётся только между началами нот на расстоянии не более
480 тиков (одной восьмой). Проверка использует точные позиции и не зависит от
сетки, темпа и размера такта. Ранее сохранённые связки продолжают загружаться
и допускают смену порядка и восстановление исходных нот.
