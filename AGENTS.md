# GRAPHBEAT — working scope

The active project is `D:/VIBECODE/PROJECTS/GRAPHBEAT`.
This is the standalone browser application, historically named BK BEAT NOTE / Ostinato.
Perform implementation and validation here. Do not redirect work to the historical
`BK BEAT NOTE`, `BK_BEAT_NOTE`, or `BK_BEAT_NOTE_WEB` directories.

Keep the musical core, playback, persistence, editor, and assets in this project.
Do not add native platform targets. Run Flutter commands from this directory.
Release output: `build/web`.

## Product goal

Users enter drum parts through the Piano Roll / Step Sequencer and receive
musically correct, readable drum notation. Preserve exact musical events while
producing deterministic notation under a chosen, saved notation style.
Some rhythms admit multiple valid spellings: distinguish musical requirements
from house-style choices, and preserve explicit user intent.

## Mandatory musical contracts

- With musical events and notation settings unchanged, changing the input grid
  must not change written durations, rests, beams, tuplet groups, exported
  notation, playback events, or selected-note loop boundaries.
- The input grid controls snapping for new input and movement. Quantizing existing
  events is a separate explicit operation. Notation settings are separate from both.
- Do not fix grid dependence by substituting a constant grid such as 1/16.
- Preserve exact attack positions, event IDs, explicitly chosen durations,
  articulations, techniques, dynamics, sticking, grace notes, and measured rolls.
- Choosing a value for new score/piano-roll input does not make its written
  duration explicit. Only resizing an already selected note fixes its duration.
  Preserve this distinction on movement and Undo/Redo; never silently clear
  ambiguous legacy flags. The duration dock uses a dot modifier, with no Auto
  button. Its rest button always shows a quarter-rest icon independently of
  the actual input duration.
- Distinguish a drum attack's inferred written duration from an explicit musical
  duration and from sample/MIDI playback length. Splitting notation must not create
  another attack or replace the continuation of a sustained event with a rest.
- Changing a voicing profile may intentionally change notation while preserving
  musical events. Preserve the established visible-duration loop contract for
  voicing changes; input-grid changes must have no such effect.

## Architecture for notation work

Separate musical events, input settings, notation settings, musical analysis,
and rendering. Prefer incremental improvements to a wholesale application rewrite.

Develop a shared notation plan consumed by screen views and PDF export. It should
describe exact positions, written durations, voices, rests, explicit tuplet groups,
beams, necessary ties, and mappings back to source event IDs. Renderers must not
independently infer rhythmic meaning or detect tuplets from the input grid.

Use `MusicalPosition` for exact musical calculations. Convert to approximate values
at coordinate/audio boundaries, not during rhythmic analysis. Keep grid settings
out of musical engraving inputs and caches; they remain valid for input geometry.

Model meter hierarchically: measure, beat groups, beats, subdivisions. Distinguish
3/4 from 6/8 and support saved additive groupings such as 7/8 = 2+2+3, 2+3+2, or 3+2+2.
Represent tuplets with explicit boundaries, members, base values, and ratios.
The default 11/8 engraving style is 3+3+3+2; saved beat groups override it.
Ordinary eighth notes in 6/8 are not triplets. A finer binary subdivision must not
be mistaken for a tuplet. Preserve explicit interpretation for ambiguous cases.

Choose rhythmic spellings in this order: exact musical meaning, valid metric and
tuplet structure, readable beats and syncopations, contextual consistency, then
compactness. Use distinct rules for notes and rests, including whole-measure rests.
Do not blindly minimize symbol count or split every note at every beat.

Preserve `Linear`, `Hands / feet`, and `Drums / cymbals` profiles and manual stem/beam
overrides. Resolve incompatible simultaneous rhythms or explicit durations without
collapsing away their meaning. Keep notation settings persistent and undoable where
appropriate; maintain compatible loading of older projects and explicit migrations.

Screen, Pages, and PDF must agree musically, although layout may differ. Coordinate
mapping for selection, hit-testing, and playhead movement must match the rendered
view, including non-proportional notation spacing.

Notes and entered rests must not occupy the same instrument interval. Editing
clips overlapping rests while preserving their silent tails and Undo history;
notation also resolves legacy conflicts using exact positions without rewriting
loaded source events. Independent voices may legitimately contain a rest and
another instrument's note at the same time: do not globally hide such rests.
Use the shared cached screen/PDF rest layout to prevent visual overlap with
noteheads, stems and beams. The dot toolbar control is a centered geometric
5-by-5 circle rather than a font glyph.

## Notation implementation and regression checks

The grid-dependence audit has been addressed with a shared, cached
`StaffRhythm.plan(Measure, StaffVoicing)`. Grid settings are absent from
analysis, beam planning, rendering APIs and selection-loop engraving inputs.
`NotationPlan` supplies exact tokens, independent voice lanes, 3:2 groups,
beam links, ties/source-event mappings, accents and dynamic contours.
Screen views and PDF consume this interpretation without detecting tuplets.

Saved `Measure.notation` settings include additive beat groups, automatic
triplet recognition and explicit triplet hints for ambiguous rhythms. JSON v18
and database schema 27 preserve these settings; older files use defaults.
Do not reintroduce input-grid dependencies or quantize existing events implicitly.

Regression tests live in `test/domain/notation_plan_test.dart`,
`test/domain/notation_persistence_test.dart` and
`test/presentation/notation_render_test.dart`. The unchanged-score matrix covers
all ten input grids and all three voicings. The 0/320/640 snare example must
remain three eighth-note triplet symbols, including one group and one beam.
Use `--dart-define=NOTATION_REVIEW=true` with the render tests to regenerate
representative PNG/PDF/project examples under `build/notation-review`.
`tool/prepare_notation_browser_audit.mjs` creates an isolated browser-audit page
in Web build output for observing actual Web Audio starts during grid changes.

Automatic recognition supports non-nested 3:2 groups. Ambiguous sparse patterns
use a deterministic broader valid group; explicit hints preserve user intent.
Do not expand arbitrary or nested tuplets at the expense of core notation cases.

## Validation and reporting

Choose tests appropriate to the affected behavior. For notation work, cover:
- The same unchanged score across every supported input grid.
- Straight subdivisions, syncopations, quarter/eighth/sixteenth triplets, tuplets
  with rests, and mixed straight/tuplet passages.
- 3/4, 6/8, 12/8, and additive 5/8 and 7/8 groupings.
- Multiple voices, explicit durations, ghost notes, accents, grace notes, and rolls.
- Correct time coverage of active voices without unintended gaps/overlaps;
  preservation of attacks without shifts, losses, or duplicates.
- Screen/Pages/PDF agreement, source-ID selection mapping, stable loops on grid
  changes, saving/reloading, backward compatibility, and undo/redo.

Combine domain tests with relevant widget/integration tests and browser/PDF visual
inspection. If playback is affected, verify scheduled audio events separately:
playhead movement alone does not prove audio correctness.

Use official Dorico, MuseScore, or LilyPond documentation when validating unfamiliar
notation rules. Passing automated tests alone does not establish professional
readability; provide representative visual examples for review.

Report implemented behavior, adopted musical/style rules, verification actually
performed, and remaining limitations. Never claim checks that were not run.
