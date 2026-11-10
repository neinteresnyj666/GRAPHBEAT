# Drum recordings and metronome samples

Актуально на 10 ноября 2026. Исходные пользовательские WAV лежат в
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

Выходной WAV mono PCM16 48 kHz. Входные источники остаются в каталоге assets;
не выполняйте повторное преобразование/нормализацию без отдельного требования.
