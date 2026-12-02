# Drum recordings and metronome samples

Актуально на 2 декабря 2026. Исходные пользовательские WAV лежат в
`assets/audio/drums/`; имена с пробелами нормализованы подчёркиваниями. Drum
samples и выбранные пользователем Ableton metronome recordings предварительно
загружаются в cached sample bank.

Playback and WAV export share the same cached sample bank and renderer.
Output is mono PCM16 at 48 kHz. Note velocity still controls gain.

| Instrument | Recording |
| --- | --- |
| Hi-Hat / Closed Hi-Hat | closed_hi-hat.wav |
| Hi-Hat / Closed Hi-Hat, Accent | closed_hi-hat_accent.wav |
| Hi-Hat, Open / Open Hi-Hat | open_hi-hat.wav |
| Pedal Hi-Hat | pedal_hi-hat.wav |
| Pedal Hi-Hat, Foot splash / Hi-Hat Splash child instrument | hi-hat_splash.wav |
| Hi-Hat, Half-open | hi-hat_half_open.wav |
| Snare | snare.wav |
| Snare, Accent | snare_accent.wav |
| Snare, Ghost | snare_ghost.wav |
| Kick | kick.wav |
| High / Mid / Low / Very Low Tom | high_tom.wav / mid_tom.wav / low_tom.wav / very_low_tom.wav |
| Crash High | crash_high.wav |
| Crash Medium | crash_medium.wav |
| Ride | ride.wav |
| Ride Edge | ride_edge.wav |
| Ride Bell | ride_bell.wav |
| China | china.wav |
| Cowbell | cowbell.wav |
| Splash | splash.wav |
| Stack | stack.wav |
| Snare, Cross-stick | cross_stick.wav |
| Snare, Rimshot | snare_rimshot.wav |
| Snare, Rimshot Ghost | snare_rimshot_ghost.wav |
| Crash High Choke / Crash Medium Choke / Ride Edge Choke | crash_high.wav / crash_medium.wav / ride_edge.wav (matching recordings with a short choke tail) |
| Ride / Ride Bell, Choked (temporary) | ride_choked_temp.wav |
| China / Splash / Stack, Choked (temporary) | china_choked_temp.wav / splash_choked_temp.wav / stack_choked_temp.wav |

Для хай-хэта с акцентом применяется `closed_hi-hat_accent.wav`; Snare ghost
использует `snare_ghost.wav`. Snare accent использует отдельный accent файл.
У остальных акцентированных инструментов используется их обычный семпл с
повышенной velocity. Обычные ghost-события (где артикуляция поддерживается)
используют соответствующую доступную семпл/velocity логику.

Closed/pedal hats choke хвост открытого hi-hat, в том числе через границу такта.
Playback и WAV export используют drum sample bank; метрономовые верхний и
обычный клики используют отдельные записи Ableton `MetronomeUp.wav` и
`Metronome.wav`. `Click only` отключает звучание музыкальной партии на время
проигрывания, оставляя метроном.

Игровая техника хранится отдельно от динамической артикуляции. `halfOpen`
выбирает отдельный WAV и затем затихает при последующем closed/pedal
ударе; `choked` ограничивает хвост тарелки.
Side-stick (cross-stick) и rimshot выбирают отдельные записи. Ghost rimshot
использует собственный файл. Foot splash на педальном хэте звучит из
`hi-hat_splash.wav`, отдельно от тарелки Splash; на стане он использует
открытую головку хай-хэта в нижней позиции педали. Отдельная строка Hi-Hat Splash
использует тот же take на нижней позиции. Choke у Crash High, Crash Medium и
Ride Edge оставляет тембр своей тарелки и ограничивает её хвост.
Cross-instrument grace hits намеренно используют
уже существующий sample каждого выбранного инструмента.

Double-stroke roll повторяет обычный инструментальный WAV с равномерными атаками
внутри duration основной ноты. Offline WAV renderer и browser playback
используют одинаковую временную раскладку; для grace на самой первой доле
экспорт добавляет pickup silence, чтобы сохранить слышимое разделение атак.
MIDI file export не реализован.

Выходной WAV mono PCM16 48 kHz. Входные источники остаются в каталоге assets;
не выполняйте повторное преобразование/нормализацию без отдельного требования.
