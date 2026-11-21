# Measured rolls

First click adds one slash and preserves the visible note value. Subsequent
clicks cycle only valid densities. At PPQ 960 the performed binary steps are:

| Written value | 1 slash | 2 slashes | 3 slashes |
| --- | --- | --- | --- |
| Whole / half / quarter | 480 | 240 | 120 |
| Eighth | 240 | 120 | 60 |
| Sixteenth | 120 | 60 | unavailable |
| Thirty-second | 60 | unavailable | unavailable |

Never exceed a written 64th. Four 16ths remain four sources with one slash and
play eight 32nds. Two eighths remain two sources and play four 16ths. Compatible
adjacent selected 64ths compress pairwise into one 32nd with one slash; an isolated
64th stays unchanged. Original snapshots and relative velocities are retained in
sourcePair for removal, Undo and portable/SQLite round trips. Already written
32nds are never merged. Different articulations, grace groups and ties are not
silently combined.

RollSpec stores relative slashes, writtenDurationTicks and compact/expanded view.
The written value is independent of input Grid and voicing. Explicit tuplets scale
the repeat step by exact performed/written duration. Dotted values retain their
base subdivision and exact tail. Inferred notes freeze their currently visible
length on assignment, so a short input gate cannot change the written value.
Explicit duration edits reset to one slash. Undo restores prior values and gates.

Only onsets strictly before the exact source end are generated. Tempo changes
seconds, never attack count. Audio, derived small grid diamonds and expanded
notation consume the same RollSpec offsets. Small diamonds address their parent;
they do not create separate source notes. Expanded notation uses transient IDs
and maps back to original IDs for selection/loops. Coincident same-instrument
source attacks retain compact engraving to avoid ambiguous duplicate heads.

Canvas and SVG/PDF reuse the existing StaffOrnamentLayout slash polygons,
including whole notes without stems. Primary click cycles density; secondary
click offers compact/expanded and removal. No buzz/unmeasured rolls or legacy
counted-roll migration are included during development.

## Drag regression retained

The loop scheduler gates preparation by each grace occurrence's own time rather
than the later principal anchor. Anchor still controls ownership/cutoff. A drag
matches ordinary snare attacks at 80/160 ticks before a kick at 240. Sampled PCM
is identical at 60, 90, 120 and 180 BPM. Prior browser timing evidence is retained
in build/auto-roll-review/browser-drag-timing.json.

## Validation

Targeted tests cover relative-rate matrices, a 64th ceiling, inferred values,
written triplets, 64th-pair restoration and sampled/synthesized PCM equality,
portable/SQLite persistence, all voicings, compact/expanded notation and source
mapping, SVG ornaments, widget menu/marker selection and grid gestures.
The unrelated duration-toolbar dot-centering test has a pre-existing 2 px
expectation discrepancy; it is outside this roll change.

Validation on 2026-11-21: 103 targeted tests passed, followed by 7 final
controller/widget checks after selection-preservation cleanup. Flutter analyze
reported no issues; release Web build succeeded. In the actual browser, seven
complete two-second loops each scheduled the expected 16 attacks for four 16ths,
two eighths and a half-note, all with one slash. Maximum Web Audio start-time
error was 3.6e-15 seconds. This is scheduled timing, not speaker latency.
Browser also verified the 16th-note 1->2->1 cycle and expanded/compact conversion.
Evidence: build/auto-roll-review/browser-relative-roll-timing.json and
browser-relative-rolls.png; disposable fixture: relative-rolls.ost.
