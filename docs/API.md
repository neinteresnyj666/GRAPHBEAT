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
| DrumNote.beamDirective | Правило исходящего ребра: `automatic`, `connect`, `breakBeam`, `breakSecondary` |
| DrumInstrument.isCymbal / isHiHat | Семейство, а не конкретная артикуляция; `stack` — cymbal instrument |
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

Музыкальные правки вызывают `_commit`. При воспроизведении они останавливают
устаревший аудиоснимок; изменение только tempo применяется в текущем engine.
Playback-настройки click/loop меняются без остановки. Методы вида/выделения не
создают новую музыкальную версию.

| Метод | Поведение / пустой случай |
| --- | --- |
| build | Начальное состояние с примером; очищает стеки |
| selectMeasure | Выбор существующего такта; по умолчанию очищает выбранные объекты, range можно сохранить явно |
| selectNote | Проверяет measureId/noteId, выбирает оба |
| clearSelection | Очищает выбранные ноты/рамку и связанный с выделением loop |
| addNote | Сначала точный existing lookup, затем snapping; создаёт уникальный ID и ограничивает duration |
| removeNote | Проверяет существование, удаляет и при необходимости снимает selection |
| removeSelectedNote | Удаляет текущую ноту или множество выбранных объектов |
| setArticulation | Проверяет поддержку инструментом, меняет articulation и defaultVelocity |
| setBeamDirective | Применяет правило рёбер к соседним выбранным атакам одного голоса в такте; `automatic` сбрасывает директиву |
| setTempo / incrementTempo | Абсолютный/относительный BPM с clamp; совпадение не создаёт history |
| notesOutsideSelectedMeasure | Предварительная оценка для диалога смены размера |
| setSelectedTimeSignature | Применяет размер; подтверждение уже должно быть получено UI |
| setGrid / setGridMode | Сохраняемая subdivision и режим Straight/Triplet; текущие ноты не квантуются заново |
| setZoomPercent / zoomIn / zoomOut | 65–160%, шаг кнопок 10 |
| addMeasure | Пустой такт в конце с размером выбранного; новый такт выбран |
| openPattern | Заменяет проект, очищает историю, включает используемые инструменты |
| newPattern | Новый ID, 90 BPM, один такт 4/4; вызывающий UI проверяет имя |
| rename | trim, пустое/равное игнорируется, остальное undoable |
| duplicateMeasure | Вставляет копию следом, выдаёт новые ID такту и всем нотам |
| setMeasureSection | Назначает/снимает название композиционного раздела в undoable состоянии |
| duplicateSection | Копирует смежный раздел после оригинала, назначает уникальную метку и новые ID |
| deleteMeasure | Нельзя удалить единственный такт; после удаления выбирает ближайший |
| reorderMeasure(delta) | Сдвиг позиции в пределах списка, сохранение выбранного ID |
| toggleInstrument | Видимость строк, минимум одна; не mute |
| moveSelectedNote(steps) | Сдвиг на steps × grid.tickStep; запрет конца такта/занятого onset |
| moveSelectedNoteRow(delta) | Перемещает выбранную ноту по видимым строкам инструментов |
| fillInstrumentPattern / clearInstrumentNotes | Заполнение периодом шага или очистка инструмента в такте либо во всех тактах |
| replaceInstrument / canReplaceInstrument | Заменяет видимую строку и ID её нот на свободный целевой инструмент |
| addScoreNote | Добавляет ноту из score preview с заданными инструментом, tick и длительностью |
| selectNotes / toggleNoteSelection / copySelectedNotes / cutSelectedNotes / pasteNotes | Выбор отдельных объектов и операции clipboard |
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
| _paintNotes | Реальные события и preview в hover/edit-позиции, включая занятую ноту |
| NoteMarkerPainter.paint | Наклонные головки и крестики в партитуре, accent/open/ghost, preview и playhead |
| GridHitPainter.paint | Стабильный ромб ввода для инструмента; допустимые articulation glyphs и полупрозрачный hover preview |
| _paintSolidHead / Cross / CircleCross / Diamond / Triangle | Головки инструментов |
| _paintAccent / Open / GhostParentheses | Артикуляционные знаки |
| NotationGroupingPalette | Вертикальная панель ручных директив для рёбер выбранных нот |
| NotationCanvas._cellFor | Приоритет actual note hit над текущей сеткой |
| _handleHover / _clearHover | Локальное transient-состояние pointer |
| _handleTapUp | Шапка выбирает такт; пустая ячейка добавляет, ромб удаляет; Ctrl-click переключает object selection |
| _handleSecondaryTap | Контекстное меню артикуляций существующей ноты; browser context menu подавлено |
| _handleDragStart / _handleDragUpdate / _handleDragEnd | Перемещение ноты и свободная рамка выбора объектов |
| _semanticsLabel | Сводка тактов, голосов и ударов для accessibility |
| didUpdateWidget | Сброс hover при изменении geometry |

## Хранилище и формат

| API | Контракт |
| --- | --- |
| ProjectDatabase(executor?) | Подставляемый executor для тестов; рабочее браузерное хранилище использует SQLite WASM и локальные worker/WASM assets |
| schemaVersion / migration | v21; v20→v21 добавляет Bars.tuplets с default `[]`; v19→v20 добавляет nullable Hits.exactTime; более ранние миграции см. `docs/ARCHITECTURE.md`; foreign keys включены |
| Measure.teacherNote / EditorController.setMeasureTeacherNote | Заметка к одному такту до 1000 символов; trim/очистка, Undo/Redo, локальное хранение и перенос через `.ost` |
| DrumNote.teacherComment / EditorController.setNoteTeacherComment | Заметка к одной ноте до 1000 символов; контекстное редактирование, Undo/Redo, SQLite и `.ost` JSON v8+ |
| DrumNote.technique / EditorController.setTechnique | Игровая техника, независимая от dynamics articulation; проверка поддержки инструментом, групповое редактирование выбранных нот, Undo/Redo, SQLite и `.ost` JSON v9+ |
| DrumNote.graceGroup / EditorController.setGraceGroup | Связанный flam/drag/ruff перед основной нотой; использует существующий sample инструмента, сохраняется в JSON v10+ и SQLite |
| DrumNote.roll / EditorController.setRollSpec | Single/double/triple/buzz measured roll с количеством и lead hand; диалог настройки и групповое применение; графика стана/сетки, WebAudio и WAV; JSON v11+, SQLite |
| listProjects(favoritesOnly) | Метаданные по modified descending; опционально только избранное |
| listProjectMeters | Размеры тактов по проектам без загрузки нот и аудиосэмплов |
| setFavorite / setCollection / setLibraryMetadata | Обновляют локальные метаданные библиотеки независимо от музыкального snapshot; классификация хранит стиль и уровень 1–5 |
| saveDictationSession / listDictationSessions(limit) | Сохраняют локальный снимок результата диктанта и отдают последние попытки по completedAt descending; история независима от проектов и `.ost` |
| savePracticeSession / listPracticeSessions(limit) | Сохраняют диапазон грува, темп до/после, чистые серии, длительность и заглушённые инструменты; локальная история не меняет проект |
| save(pattern) | Транзакционный upsert + полная замена дочерних строк этого проекта |
| load(id) | Транзакционный согласованный снимок; неизвестный ID — ошибка |
| remove(id) | Каскадное удаление; API существует, команды в UI нет |
| PatternCodec.encode | JSON v15, включает kit, секции, точное rational timing и tuplets с portable event indexes, заметки тактов/нот, техники, форшлаги, measured rolls, R/L sticking, mix, portable WAV overrides и варианты; без локальных note IDs и view state |
| PatternCodec.decode | Принимает v1–v15; версии до v15 не содержат tuplets, до v14 — exact-time; проверяет совместимость с инструментом, проекции времени и tuplet links, создаёт новые ID |
| PracticeAssignment.encode/decode | Проверяемый `.osttask` с полным проектом, инструкциями и включительным диапазоном тактов |
| ProjectRepository / LocalProjectRepository | Граница хранения, используемая проектными и учебными экранами; текущий адаптер — локальная SQLite |
| adaptRhythmDifficulty(settings, score) | Ограниченно увеличивает/уменьшает плотность и доступные длительности при включённой адаптации |
| WebMidiInput | Web MIDI Note On передаётся в общий audio-clock путь регистрации ответа диктанта; требует поддержки Web MIDI и разрешения пользователя |
| EditorController.createVariation / switchVariation | Сохраняет текущий рисунок как вариант и переключает активные ноты undoable-командой |
| EditorController.renameVariation / deleteVariation | Переименовывает вариант с уникальным именем или удаляет его; активный переход заменяется оставшимся вариантом |
| SavedPattern.build / mark | null до сохранения, затем точный сохранённый snapshot |
| ProjectActions.run | busy-защита и обработка ошибки в SnackBar |
| allowSwitch | Dirty-confirmation для команды, заменяющей данные активной сессии |
| nameDialog | Имя ≤120 символов, trim, отмена → null |
| export | Имя файла очищается, getSaveLocation, XFile.saveTo; отмена — no-op |
| createProjectFromTemplate | Создаёт Blank, Basic rock, Waltz 3/4, Compound 6/8 или Half-time 4/4; выдаёт свежие ID проекта, тактов и нот |
| action | save/new/rename/open/project import-export/assignment import-export/wav/png/pdf; routing побочных эффектов |

## Аудио

| API | Контракт |
| --- | --- |
| PatternAudio.sampleForTick | round(tick × 60 × 48000 / (tempo × 960)) |
| PatternAudio.render | Детерминированный PCM16 mono WAV; ≤10 минут, optional click |
| renderAudio | Top-level callback для Flutter compute |
| PlaybackState | playing, busy, click, loop, clickOnly, metronomeRate, tick, error; UI без прямого владения аудиоресурсами |
| PlaybackController.build | Подписка на смену pattern, начальное состояние, регистрация cleanup |
| InstrumentMixSettings | Gain, accent gain, mute и solo на каждую дорожку; хранится в DrumPattern и JSON v6+ |
| InstrumentSample | Имя и base64 PCM WAV на инструмент; project-embedded, ≤2 MiB each / ≤8 MiB total |
| toggle | Stop при playing/busy, иначе render/prepare/play с generation guards |
| stop | Инвалидирует pending render, очищает позицию, останавливает player |
| previewInstrument | Немедленный семпл инструмента для постановки/перетаскивания нот; ошибки аудио проглатываются |
| toggleClick / toggleLoop | Меняет настройку без остановки уже работающего транспорта |
| setClickOnly / setClickRate / setTempo | Обновляет click-only, четвертую/восьмую/16-ю частоту метронома или BPM в текущем engine |
| onPositionChanged | Перевод фактической позиции плеера в ticks modulo длины |
| onPlayerComplete | Сброс playing для неповторяющегося режима |
| ref.onDispose | Отмена подписок, освобождение player, инвалидация generation |

## Экраны и общие компоненты

| Компонент | Ответственность |
| --- | --- |
| main / _Startup.restore | Widgets binding, открытие библиотеки, восстановление, Retry |
| OstinatoApp / appRouter / AppRoutes | MaterialApp.router с маршрутом ProjectTabsHost |
| ProjectTabsHost | Хранит список вкладок, активный ID и дочерние ProviderContainer с независимыми editor/playback/saved providers |
| ProjectTabSession | ID вкладки, её ProviderContainer и FocusNode |
| ProjectTabsScope.openProject(pattern, markSaved) | Открывает проект новой вкладкой; использует общий родительский container и локальное состояние проекта |
| ProjectTabsBar | Переключение/закрытие вкладок, активное имя и индикатор сохранения |
| EditorScreen.tabsBar / focusNode | Точка встраивания полосы вкладок под мастхедом и отдельный фокус клавиатуры |
| EditorScreen | Комбинация панелей, shortcuts, подтверждение смены размера, context-menu routing |
| _ScoreAndGrid | Выбор режима отображения и вертикальная адаптация |
| EditorMasthead / _ProjectName / _metaLine | Brand, имя/метаданные активного проекта, hover-glow и inline-переименование, save/project/history/help |
| showProjectNameDialog | Модальный выбор после изменённого имени: переименовать проект или создать новый |
| EditorTransportBar | Play, TempoControl, metronome, loop |
| EditorScoreHeader / EditorChoices | Выбор Grid/Mode, zoom, metronome popup |
| EditorWorkspace | Общая geometry rail/canvas, scroll controllers, прокрутка после добавления |
| ScoreView | Подключение StaffPainter к editor/playback, выбор ноты тапом |
| InstrumentRail | Подписи и glyph видимых инструментов |
| EditorSelectionBar | Measure/Grid/Mode controls в нижней панели |
| EditorStatusBar | Консервативный dirty/saved indicator |
| TempoControl wheel / showTempoDialog | BPM по колёсику, точный ввод, Tap Tempo; slider удалён |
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

## Текущие клавиатурные контракты — 10.11.2026

| Ввод | Контракт |
| --- | --- |
| Цифры 1/2/3/4 | Выбирают 960/480/240/120 ticks и прямую сетку 1/4/1/8/1/16/1/32; текущий Triplet/Straight mode сохраняется |
| ← / → в score edit | Перемещает preview на `placementDurationTicks`, ограничивая его текущим тактом |
| ↑ / ↓ в score edit | Переключает категории kick → snare → hi-hat → cymbals → toms → perc |
| Удерживать E + ↑ / ↓ | Циклически меняет вариант инструмента в текущей подгруппе |
| W / Q в score edit | Добавить / удалить ноту под preview |
| Ctrl/Cmd+C/X/V | Копировать, вырезать и вставить выбранные объекты; paste учитывает insertion cursor |
| Ctrl/Cmd+S/Z, Redo, Delete/Backspace, Escape, Space | Save, undo/redo, delete, clear selection, playback; см. USER_GUIDE |
| колесо над Grid/Mode | Переключает соответствующее значение |
| Alt+wheel / Shift+wheel над сеткой | Zoom к указателю / горизонтальная прокрутка |
| Ctrl+wheel / Ctrl+Shift+wheel / Alt+Shift+wheel над сеткой | Высота строк / subdivision / Straight-Triplet mode |

InstrumentRail primary click открывает меню add/replace/delete; secondary click
открывает fill/clear меню. `NotationGroupingPalette` изменяет только
гравировку рёбер и использует общий выбор объектов. Score edit state и E-held
modifier локальны для ScoreView, общие действия/clipboard подключены в EditorScreen. DOM wheel
обработчик в EditorWorkspace подавляет browser default только для описанных
модификаторных сочетаний.
