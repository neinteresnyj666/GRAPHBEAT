# Rhythm Dictation: MIDI input recovery — 2026-11-18

The existing event parser accepts Note On on every channel and ignores Note Off,
zero-velocity Note On and realtime clock packets. That behaviour and the original
event.timeStamp path are preserved; scoring and input compensation are unchanged.

Browser regressions reproduced three adapter defects before the fix:

- Default connection depended on port enumeration order and could select
  `MIDIIN2 (Launchkey Mini MK3)` rather than `Launchkey Mini MK3`.
- A cached closed input was returned as connected without reopening it.
- Replacing the MIDIInput object during reconnect left the listener on the old
  object, even when the replacement used the same port ID.

Default selection now prefers musical ports over DAW/MIDIIN2 endpoints. Explicit
device selection is respected. MIDIAccess statechange rebinds the chosen ID,
opens a closed port and updates the controller's connection state. Explicit
disconnect removes both listeners and closes the port; stale async connections
are guarded by a generation counter. No new debounce or timestamp delay is added.

Windows enumeration confirmed that Launchkey Mini MK3 and its MIDIIN2 endpoint
are present. The user's physical key/pad response in Zen still requires their
control press; no hardware-latency measurement is claimed.

Validation:

- The standalone compiled browser probe failed 3/4 cases before and passed all
  four after: real MIDIMessageEvent parsing, port selection, object replacement
  and reopening a closed port. This uses synthetic ports, not physical keypresses.
- 12 rhythm dictation/input-timing tests passed (`build/midi-dictation-tests.log`).
- Analyzer: no issues (`build/midi-reconnect-final-analyze.log`).
- Framework Chrome tests were added under `test/web`, but that runner stalled
  while loading and was cancelled; it is not counted as passing. The executable
  standalone browser probe covers the adapter with the same fixtures.

To reproduce the standalone probe after a Web build:

```powershell
dart compile js tool/midi_input_probe.dart -o build/web/midi-input-probe.js
Copy-Item -LiteralPath tool/midi_input_probe.html -Destination build/web/midi-input-probe.html
```

Serve `build/web` with the project's local server and open
`/midi-input-probe.html`. Expected summary: `0 failures`.

Reference: [Web MIDI port lifecycle](https://www.w3.org/TR/webmidi/).
