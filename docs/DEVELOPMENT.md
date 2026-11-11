# Разработка и проверка браузерной версии

Актуально на 10 ноября 2026. Работа в этой папке ограничена браузерной версией;
не добавляйте сюда native-платформы. См. [AGENTS.md](../AGENTS.md) и корневой
[README](../README.md).

## Среда и запуск

Нужны Flutter SDK, Dart из Flutter и Node.js. Зависимости зафиксированы в
`pubspec.lock`. Команды выполняются из корня проекта:

```powershell
dart pub get
dart run build_runner build
dart format lib test tool/check_examples.dart
dart run tool/check_examples.dart
flutter analyze --no-pub
flutter test --no-pub
flutter build web --release --no-pub
node tool/serve.mjs
```

Если `flutter pub get` на Windows требует включённой поддержки symlink, используйте
`dart pub get`, не меняя глобальные настройки системы. `build/web` — готовый
артефакт релиза. `START_OSTINATO.cmd` запускает его локальный HTTP-сервер.
Не открывайте `index.html` через `file://`: SQLite WASM и worker требуют HTTP.
Сервер по умолчанию слушает `127.0.0.1:5173`; другой порт образует отдельный
browser origin и отдельную библиотеку проектов.

## Области кода

- `lib/features/editor/domain/` — музыкальные модели, PPQ, сетка и гравировка.
- `lib/features/editor/presentation/controllers/` — pattern, view state,
  выделения объектов/диапазонов, курсор вставки и история.
- `lib/features/editor/presentation/widgets/` — workspace, инструментальная
  панель, обработчики мыши/клавиатуры и score edit mode.
- `lib/features/playback/` — аудиосэмплы, WAV рендер и Web Audio transport.
- `lib/features/projects/` — Drift/SQLite, JSON и PNG/PDF/WAV export.
- `web/` — Flutter bootstrap, SQLite WASM и worker.

Клавиатурные контракты и колесо подробно собраны в
[USER_GUIDE.md](USER_GUIDE.md); музыкальные единицы — в
[NOTATION.md](NOTATION.md). При изменении input behavior обновляйте их вместе
с тестами соответствующего слоя.

## Автоматические проверки

Тестовые каталоги покрывают domain сущности/редактирование, SQLite, контроллер,
геометрию, нотное разложение и экран редактора. Полный запуск:

```powershell
flutter analyze --no-pub
flutter test --no-pub
flutter build web --release --no-pub
```

Исторические результаты релизной проверки находятся в
[QA_REPORT.md](QA_REPORT.md); их дата указана отдельно и не означает, что эти
проверки повторялись при каждом последующем обновлении.

## Ручная проверка редактора

1. Откройте приложение через локальный сервер; проверьте восстановление
   сохранённого проекта и индикатор SAVED LOCALLY/UNSAVED CHANGES.
2. На сетке проверьте добавление пустым щелчком, удаление щелчком по ромбу,
   drag ноты, Ctrl-click selection и пакетную артикуляцию.
3. Проверьте click по линейке, Alt/Shift/Ctrl wheel и сочетания wheel для
   grid subdivision и Straight/Triplet режима.
4. Проверьте выделение диапазона и объектов: общая временная рамка на стане и
   сетке; object selection не меняет playback start; ruler range задаёт loop.
5. Проверьте Score edit: двойной щелчок такта, ←/→, ↑/↓, удержание E вместе
   со стрелкой, W/Q, цифры 1–4 и выход из режима кликом вне стана.
6. Проверьте группировку рёбер: выделите соседние ноты на стане и сетке,
   примените connect, breakBeam, breakSecondary и automatic. Убедитесь, что
   паузы и невыделенные атаки не перескакиваются, а длительность и звук не
   меняются. Проверьте Undo/Redo, сохранение/загрузку JSON/SQLite и PDF.
7. Установите курсор линейки/стана и проверьте старт с этой позиции; проверьте
   запуск с диапазона Loop и его изменение во время playback без скачка назад.
8. Во время воспроизведения поменяйте темп, click-only, click rate и Loop;
   убедитесь, что transport не останавливается.
9. Переключите и закройте несколько вкладок с несохранёнными правками; проверьте
   подтверждение закрытия, независимые Undo/Redo и восстановление последнего
   сохранённого проекта.
10. Сохраните, перезагрузите, импортируйте/export JSON и скачайте WAV/PNG/PDF.
   PDF должен оставаться векторно масштабируемым при увеличении.

Не делайте выводов о качестве аудиовыхода только по движущемуся playhead;
латентность и gapless loop требуют отдельной проверки реального браузера/устройства.

## Известные границы

- Приложение не добавляет MIDI/MusicXML export или cloud sync.
- PDF содержит одну широкую систему; ручной page breaking отсутствует.
- Автосохранения каждого изменения нет: используйте Save.
- Микроритм между квантами модели (40 ticks) не поддерживается.
- Библиотека браузера зависит от origin и профиля браузера.

Не описывайте ранее реализованные score edit, drag, multiselect, PDF и настройку
loop как будущие задачи: их актуальные контракты приведены в пользовательском
руководстве.
