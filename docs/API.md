# Справочник функций и компонентов

Пути ниже относительно корня проекта. Для точных типов параметров смотрите
исходник и Dartdoc-комментарии. Методы Flutter build/paint/dispose описаны
по роли компонента, стандартные copyWith/toString/equality — по общему контракту.
Сгенерированные Drift-accessors не являются вручную поддерживаемым API.

## Музыкальные сущности — lib/features/editor/domain/entities

| API | Вход / результат / контракт |
| --- | --- |
| MusicalTime.clampTempo(bpm) | Возвращает int в диапазоне 30–300 |
| TimeSignature.measureTicks | numerator × 3840 / denominator |
| denominatorUnitTicks | Длительность единицы знаменателя |
| isCompound, pulseCount, pulseTicks | Правила пульса, описанные в NOTATION.md |
| TimeSignature.label | Строка numerator/denominator; equality по двум числам |
| GridSubdivision.tickStep | 960 / divisionsPerQuarter, точное целое |
| GridSubdivision.stepCount(signature) | Округление числа ячеек вверх, включая неполную последнюю |
| DrumNote.endTick | tick + durationTicks, относительно начала такта |
| DrumNote.copyWith | Новый объект с прежним ID; не выполняет snapping |
| DrumInstrument.isCymbal / isHiHat | Семейство, а не конкретная артикуляция |
| supportedArticulations | normal/accent, ghost при supportsGhost, open для hiHat |
| DrumKit.byId(id) | Инструмент или null |
| DrumKit.requireById(id) | Инструмент либо ArgumentError при неизвестном ID |
| Measure constructor / _validate | Неизменяемый список; проверка границ, инструмента, дубля instrument@tick |
| Measure.lengthTicks | Делегирует длину TimeSignature |
| Measure.noteAt(instrumentId,tick) | Точный поиск onset, без округления |
| Measure.noteById(noteId) | Нота в этом такте или null |
| Measure.countForInstrument(id) | Число ударов по инструменту |
| Measure.notesOutside(signature) | Считает ноты с onset/end за новой границей |
| Measure.copyWith | Сохраняет ID и повторно валидирует |
| DrumPattern.measureCount / totalTicks / totalNotes | Агрегаты по упорядоченным тактам |
| DrumPattern.indexOfMeasure(id) | Индекс или -1 |
| DrumPattern.measureById(id) | Такт или null |
| DrumPattern.copyWith | Сохраняет ID/createdAt, заменяет указанные поля |

`DrumNote` хранит velocity 1–127; конструктор использует asserts. Нельзя считать
assert достаточной проверкой внешнего ввода в release: JSON проверяется отдельно.
`Measure` выполняет runtime-проверки. Данные UI ограничиваются controller/диалогами.

## Чистое редактирование — domain/services/pattern_editing.dart

Все методы принимают pattern и now, возвращают новый DrumPattern, не изменяют
исходный и не пишут Undo самостоятельно. Несуществующий measureId — ArgumentError.

| Метод | Поведение |
| --- | --- |
| addNote | Заменяет существующий onset того же инструмента или добавляет новый; нормализует перекрытия |
| removeNote | Удаляет noteId только из заданного такта; отсутствие ноты оставляет состав прежним |
| replaceNote | Заменяет по note.id; чужой ID — ArgumentError; нормализует длительности |
| setTempo | Копирует tempo и modifiedAt; controller отвечает за clamp |
| setTimeSignature | Меняет размер и удаляет целиком ноты, которые не помещаются |
| appendMeasure | Добавляет такт в конец с сохранением порядка |
| _trimOverlaps | Ограничивает endTick ближайшим следующим onset того же инструмента |
| _ensureMeasureExists | Общая проверка принадлежности такта проекту |

## Ритм — rhythm_calculator.dart и staff_rhythm.dart

| Метод / свойство | Контракт |
| --- | --- |
| snapTick | Округляет к ближайшей сетке, ограничивает первым/последним допустимым onset |
| stepIndexForTick | Находит индекс ячейки и ограничивает диапазоном |
| tickForStepIndex | Обратное преобразование с clamp индекса |
| pulseStartTicks | Начальные ticks пульсов такта |
| isPulseStart | Делимость tick на pulseTicks |
| cellCount | Число ячеек, округлённое вверх |
| describeTick | Подпись Beat N / Beat N.subdivision для инспектора |
| subdivisionLabels | Подписи долей и частей; при pixelsPerCell < 18 список пуст |
| StaffRhythm.voice | Полное кэшируемое покрытие одного голоса токенами |
| StaffRhythm._buildVoice | Разделение по onset/release/pulse и нотным значениям |
| StaffRhythm.position | Полупространства от верхней линии, направление вниз положительное |
| StaffToken.isRest | notes пуст |
| StaffToken.triplet / dotted | Определение поддерживаемых модификаторов duration |
| StaffToken.baseDuration | Графическая длительность без triplet/dot множителя |
| StaffToken.beams | 0–4 рёбер по baseDuration |

## EditorController — presentation/controllers/editor_controller.dart

Указанные ниже музыкальные изменения вызывают _commit и останавливают playback
через подписку на pattern. Методы выделения/вида этого не делают.

| Метод | Поведение / пустой случай |
| --- | --- |
| build | Начальное состояние с примером; очищает стеки |
| selectMeasure | Выбор существующего такта, clearSelection; неизвестный ID игнорируется |
| selectNote | Проверяет measureId/noteId, выбирает оба |
| clearSelection | Снимает только выбранную ноту |
| addNote | Сначала точный existing lookup, затем snapping; создаёт уникальный ID и ограничивает duration |
| removeNote | Проверяет существование, удаляет и при необходимости снимает selection |
| removeSelectedNote | bool: была ли нота для удаления |
| setArticulation | Проверяет поддержку инструментом, меняет articulation и defaultVelocity |
| setTempo / incrementTempo | Абсолютный/относительный BPM с clamp; совпадение не создаёт history |
| notesOutsideSelectedMeasure | Предварительная оценка для диалога смены размера |
| setSelectedTimeSignature | Применяет размер; подтверждение уже должно быть получено UI |
| setGrid | Только view state; не изменяет существующие notes |
| setZoomPercent / zoomIn / zoomOut | 65–160%, шаг кнопок 10 |
| addMeasure | Пустой такт в конце с размером выбранного; новый такт выбран |
| openPattern | Заменяет проект, очищает историю, включает используемые инструменты |
| newPattern | Новый ID, 90 BPM, один такт 4/4; вызывающий UI проверяет имя |
| rename | trim, пустое/равное игнорируется, остальное undoable |
| duplicateMeasure | Вставляет копию следом, выдаёт новые ID такту и всем нотам |
| deleteMeasure | Нельзя удалить единственный такт; после удаления выбирает ближайший |
| reorderMeasure(delta) | Сдвиг позиции в пределах списка, сохранение выбранного ID |
| toggleInstrument | Видимость строк, минимум одна; не mute |
| moveSelectedNote(steps) | Сдвиг на steps × grid.tickStep; запрет конца такта/занятого onset |
| setDuration(ticks) | Положительная длительность внутри такта; следующие атаки могут обрезать её |
| undo / redo | Перенос снимков между стеками и _restore; пустой стек — no-op |
| _commit | 100 снимков, clear redo, обновление selection/canUndo/canRedo |
| _restore | Музыка и selection из снимка, view settings остаются текущими |

`EditorState` предоставляет selectedMeasure, selectedMeasureIndex,
selectedTimeSignature, selectionMeasure, selectedNote, selectedInstrument,
selectedNoteRowIndex и visibleInstruments. Отсутствующая нота возвращает null;
selectedMeasure имеет fallback на первый такт. copyWith поддерживает
clearSelection отдельно, поскольку null сам по себе означает «не заменять».
`NoteSelection` сравнивается по паре measureId/noteId.

## Геометрия — presentation/layout/notation_geometry.dart

| API | Контракт |
| --- | --- |
| NotationGeometry factory | Из measures/instruments/grid/zoom/viewport строит одинаковую геометрию для painter и ввода |
| gridTop / contentHeight / contentWidth | Границы полосы тактов/долей и строк, полный размер прокручиваемого canvas |
| rowIndexById | Кэшированный индекс видимых строк |
| measureAtX | MeasureLayout, содержащий x, или null в зазоре |
| measureHeaderAt | Выбор такта только в полосе заголовков |
| cellAt | Cell по локальному Offset; null вне строк, в заголовке или зазоре |
| rowRect | Полная полоса инструмента |
| cellRectFor | Прямоугольник текущей ячейки по measureIndex/rowIndex/tick |
| noteRectFor | Ограниченная область головки для геометрических проверок |
| copyWith | Перестроение geometry с заменёнными параметрами |
| MeasureLayout.xForTick | Позиция начала музыкального события |
| centerXForTick | Позиция головки с полушагом визуального отступа |
| tickForX | Onset ячейки по x в такте; null вне такта |
| contains | Полуоткрытый диапазон left ≤ x < right |
| NotationCell.center / equality | Центр прямоугольника; equality по measure/instrument/tick |

## Renderer и события

| Файл / метод | Назначение |
| --- | --- |
| StaffPainter.barWidth / width | Размер системы с учётом плотности и zoom |
| StaffPainter.noteAt | Выбор исходной головки в радиусе 12 px |
| StaffPainter.text | Центрированный Inter/Bravura текст |
| StaffPainter.paint | Линии, ключ, размер, голоса, символы, рёбра, лиги, tuplets, курсор |
| StaffPainter.shouldRepaint | Изменения pattern/selection/zoom/palette/playTick |
| NotationPainter.paint | Сетка: каждый такт, заголовок, доли, сетка, выделение, hover, ноты |
| _paintMeasureHeader / _paintBeatLabels / _paintGrid | Немузыкальные ориентиры сетки по shared geometry |
| _paintSelectionHighlight / _paintHoverHighlight | Независимые визуальные состояния указателя/выбора |
| _paintNotes | Реальные события и preview в пустой hover-ячейке |
| NoteMarkerPainter.paint | Наклонные головки и крестики в партитуре, accent/open/ghost, selection ring |
| GridHitPainter.paint | Ромб ввода для любого инструмента; accent, ghost, open внутри; размер зависит от ширины ячейки, preview полупрозрачный |
| _paintSolidHead / Cross / CircleCross / Diamond / Triangle | Головки инструментов |
| _paintAccent / Open / GhostParentheses | Артикуляционные знаки |
| NotationCanvas._cellFor | Приоритет actual note hit над текущей сеткой |
| _handleHover / _clearHover | Локальное transient-состояние pointer |
| _handleTapUp | Заголовок выбирает такт; ячейка передаётся controller |
| _handleSecondaryTap / _handleLongPress | Контекстное меню только существующей ноты |
| _semanticsLabel | Сводка тактов, голосов и ударов для accessibility |
| didUpdateWidget | Сброс hover при изменении geometry |

## Хранилище и формат

| API | Контракт |
| --- | --- |
| ProjectDatabase(executor?) | Подставляемый executor для тестов либо drift_flutter native/web |
| schemaVersion / migration | v1, создание таблиц, включение foreign keys |
| listProjects | Метаданные по modified descending |
| save(pattern) | Транзакционный upsert + полная замена дочерних строк этого проекта |
| load(id) | Транзакционный согласованный снимок; неизвестный ID — ошибка |
| remove(id) | Каскадное удаление; API существует, команды в UI нет |
| PatternCodec.encode | JSON v1, без локальных ID и view state |
| PatternCodec.decode | Проверка лимитов/значений, новые ID; FormatException при плохом файле |
| SavedPattern.build / mark | null до сохранения, затем точный сохранённый snapshot |
| ProjectActions.run | busy-защита и обработка ошибки в SnackBar |
| allowSwitch | Проверка dirty и подтверждение отказа от несохранённого |
| nameDialog | Имя ≤120 символов, trim, отмена → null |
| export | Имя файла очищается, getSaveLocation, XFile.saveTo; отмена — no-op |
| action | save/new/rename/open/json/wav/png/import; routing побочных эффектов |

## Аудио

| API | Контракт |
| --- | --- |
| PatternAudio.sampleForTick | round(tick × 60 × 22050 / (tempo × 960)) |
| PatternAudio.render | Детерминированный PCM16 mono WAV; ≤10 минут, optional click |
| renderAudio | Top-level callback для Flutter compute |
| PlaybackState | playing, busy, click, loop, tick, error; UI без аудиоресурсов |
| PlaybackController.build | Подписка на смену pattern, начальное состояние, регистрация cleanup |
| toggle | Stop при playing/busy, иначе render/prepare/play с generation guards |
| stop | Инвалидирует pending render, очищает позицию, останавливает player |
| toggleClick / toggleLoop | Stop, затем смена настройки для следующего запуска |
| onPositionChanged | Перевод фактической позиции плеера в ticks modulo длины |
| onPlayerComplete | Сброс playing для неповторяющегося режима |
| ref.onDispose | Отмена подписок, освобождение player, инвалидация generation |

## Экраны и общие компоненты

| Компонент | Ответственность |
| --- | --- |
| main / _Startup.restore | Widgets binding, открытие библиотеки, восстановление, Retry |
| OstinatoApp / appRouter / AppRoutes | MaterialApp.router, единственный editor route |
| EditorScreen | Комбинация панелей, shortcuts, подтверждение смены размера, context-menu routing |
| _ScoreAndGrid | Выбор режима отображения и вертикальная адаптация |
| EditorMasthead / _metaLine | Brand, имя/метаданные, save/project/history/help |
| EditorTransportBar | Play, TempoControl, размер и статистика |
| EditorScoreHeader / EditorChoices | Выбор сетки, zoom, Add measure, пресеты |
| EditorTools | Measure/Kit/click/loop, контекстные move/duration, audio errors |
| EditorWorkspace | Общая geometry rail/canvas, scroll controllers, прокрутка после добавления |
| ScoreView | Подключение StaffPainter к editor/playback, выбор ноты тапом |
| InstrumentRail | Подписи и glyph видимых инструментов |
| EditorSelectionBar | Выбранный инструмент/позиция, ArticulationMenu, Delete |
| EditorStatusBar | Консервативный dirty/saved indicator |
| TempoControl / showTempoDialog | Шаговые кнопки, точный ввод, slider, validation |
| _setFromSlider / _onTextChanged / _apply | Согласование BPM ввода, ошибки, возврат корректного результата |
| ZoomControl | +/- и reset с отключением на границах |
| ArticulationMenu / ArticulationGlyph | Доступные варианты и соответствующий символ |
| showNoteContextMenu | Типизированный NoteMenuAction либо null при отмене |
| showStudioHelp | Справка, клавиши, текущие ограничения |
| AppButton / AppIconButton | Стиль, callback, disabled/hover/focus, tooltip |
| AppDropdown / AppDropdownItem | Типизированное меню значения и отображаемой подписи |
| AppDialog / showAppConfirmation | Адаптивный диалог; подтверждение возвращает bool |
| AppContextMenu / AppMenuItem | Типизированный popup в глобальной позиции указателя |
| AppCard / AppToolbar / AppTooltip | Поверхности, интервалы, единый tooltip |
| StudioBrand / _PulseMarkPainter | Локальная векторная марка без image asset |
| AppTheme / StudioPalette | Dark Studio ThemeData и ThemeExtension с copyWith/lerp |
| StudioTypography | Inter scale; numeric включает tabular figures, overline/figure — компактные подписи |
| AppSpacing/Radii/Durations/Breakpoints/HitTarget | Централизованные UI-константы |
| StudioThemeContext | context.studio и isCompact |
| AppScrollBehavior.dragDevices | Touch/mouse/trackpad-прокрутка |
| PlatformShortcuts | Подписи Apple/прочих платформ; не обработчик клавиатуры |
| IdFactory.next | Timestamp + sequence ID, без криптографических гарантий |
| createInitialPattern | Демонстрационный грув как обычные музыкальные данные |
| tool/serve.mjs | HTTP на loopback, проверка пути, WASM MIME и COOP/COEP |

Любой новый бизнес-метод должен документировать единицы измерения, условия
no-op/ошибки, историю изменений и побочные эффекты. Для UI build важен контракт
компонента, а не комментарий к каждому Text/Row.
