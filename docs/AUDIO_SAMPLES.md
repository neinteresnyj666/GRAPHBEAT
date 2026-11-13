# Drum recordings and metronome samples

Актуально на 13 ноября 2026. Исходные пользовательские WAV лежат в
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
| Snare | snare.wav |
| Snare, Accent | snare_accent.wav |
| Snare, Ghost | snare_ghost.wav |
| Kick | kick.wav |
| High / Mid / Low Tom | high_tom.wav / mid_tom.wav / low_tom.wav |
| Crash | crash.wav |
| Ride | ride.wav |
| Ride Bell | ride_bell.wav |
| China | china.wav |
| Cowbell | cowbell.wav |
| Splash | splash.wav |
| Stack | stack.wav |
| Snare, Side-stick (temporary) | snare_side_stick_temp.wav |
| Snare, Rimshot (temporary) | snare_rimshot_temp.wav |
| Snare, Dead stroke (temporary) | snare_dead_stroke_temp.wav |
| Tom, Dead stroke (temporary) | tom_dead_stroke_temp.wav |
| Hi-Hat, Half-open (temporary) | hi-hat_half_open_temp.wav |
| Crash / Ride / Ride Bell, Choked (temporary) | cymbal_choked_temp.wav / ride_choked_temp.wav |
| China / Splash / Stack, Choked (temporary) | china_choked_temp.wav / splash_choked_temp.wav / stack_choked_temp.wav |
| Snare / Tom, Buzz roll (temporary) | snare_buzz_roll_temp.wav / tom_buzz_roll_temp.wav |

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

Игровая техника хранится отдельно от динамической артикуляции. Для новых
вариантов добавлены временные WAV из исходного набора; их можно заменить файлами
с теми же именами без изменений в модели. `halfOpen` выбирает временный
half-open WAV и затем затихает при последующем closed/pedal ударе; `choked`
использует короткий тембр и ограничивает хвост тарелки. `deadStroke`, side-stick
и rimshot выбирают свои временные файлы. Cross-instrument grace hits намеренно
используют уже существующий sample каждого выбранного инструмента.

Single/double/triple measured rolls повторяют обычный инструментальный WAV заданное
число раз в duration основной ноты. Buzz rolls используют временный burst WAV,
который пользователь может заменить. Offline WAV renderer и browser playback
используют одинаковую временную раскладку; для grace на самой первой доле
экспорт добавляет pickup silence, чтобы сохранить слышимое разделение атак.
MIDI file export не реализован.

Выходной WAV mono PCM16 48 kHz. Входные источники остаются в каталоге assets;
не выполняйте повторное преобразование/нормализацию без отдельного требования.
