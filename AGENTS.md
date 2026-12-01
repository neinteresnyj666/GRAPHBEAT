# GRAPHBEAT — working scope

## In-app learning

Home Learn, workspace Help and F1 use the shared Learning Center. Author content
in assets/guide/{ru,en} with catalog.json and versioned lessons.json; do not restore
the old hard-coded Help bullets. Preserve the user's USER_GUIDE.md changes.
StudioCommands supplies shared binding definitions/labels. Keep focus context
explicit, especially Space in grid keyboard mode versus transport versus trainer.
Lessons run existing screens in an isolated ProviderContainer and never mutate
working project tabs. Only explicit Save creates a demo library copy. Keep demo
training out of normal history. LearningTarget resolves real render/notation
geometry; never guess cell coordinates or intercept editing pointer input.
Progress and demo recovery use a separate local-storage key. See
docs/LEARNING_CENTER.md and test/widget/learning_center_test.dart.

## Global mode navigation

Offer the shared right-edge dock in every workspace except Home, including the
Editor and Rudiments. Keep it overlay-only; do not resize the score/grid
when it opens. Rightward exit holds it open until a left/top/bottom return to
the app; never infer a physical screen coordinate. ProjectTabsHost retains lazy tool surfaces with shared navigation.
Deactivate audio, native Space capture, focus and tickers when a surface hides;
returning must not restart playback. Use AppMenuAnchor for new anchored menus so
MenuActivity blocks dock activation while menus are open. Navigator modals block
it separately. See docs/STUDIO_NAVIGATION.md and studio_edge_dock_test.dart.

The active project is `D:/VIBECODE/PROJECTS/GRAPHBEAT`.
This is the standalone browser application, historically named BK BEAT NOTE / Ostinato.
Perform implementation and validation here. Do not redirect work to the historical
`BK BEAT NOTE`, `BK_BEAT_NOTE`, or `BK_BEAT_NOTE_WEB` directories.
This file is the source of truth for the active workspace when older chat messages,
attachments, or snapshots mention other project locations. Keep code, documentation,
build output, and server operations scoped to this project.

Keep the musical core, playback, persistence, editor, and assets in this project.
Do not add native platform targets. Run Flutter commands from this directory.
Release output: `build/web`.

## Build and restart after changes

After every implementation change, rebuild the browser app with `flutter build web`
from this directory and restart the app/server serving this project's `build/web`.
Do not stop after formatting or static analysis: verify that the rebuilt output is
the version being served so the user can see the change.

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
  On MIDI diamond movement, restore inferred written duration as explicitly
  requested by the user; preserve stored gates, rolls, and all other events.
  A genuine move followed by a return to the original cell stays automatic;
  a pointer gesture that never left the original cell must not clear a value.
  Undo restores the original manual value. Score-only movements retain their
  explicit values. Never globally clear ambiguous legacy flags on load; use
  the user's explicit duration-reset command instead. The dock has no Auto
  button. Its rest button always shows a quarter-rest icon independently of
  the actual input duration.
- Distinguish a drum attack's inferred written duration from an explicit musical
  duration and from sample/MIDI playback length. Splitting notation must not create
  another attack or replace the continuation of a sustained event with a rest.
- Changing a voicing profile may intentionally change notation while preserving
  musical events. Preserve the established visible-duration loop contract for
  voicing changes; input-grid changes must have no such effect.
- Loop Playback left-click toggles the existing range/measure loop. Right-click
  toggles the mutually exclusive section-loop mode: an explicit time selection
  wins; otherwise use the contiguous section containing the selected measure.
  During section playback, keep the score and sequencer focused on the measure
  currently sounding. Preserve existing loop activation/cutoff scheduling.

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
The default 11/8 engraving style is 3+3+3+2; 8/8 is 3+3+2 (user-confirmed).
Saved beat groups override these defaults.
Ordinary eighth notes in 6/8 are not triplets. A finer binary subdivision must not
be mistaken for a tuplet. Preserve explicit interpretation for ambiguous cases.

Choose rhythmic spellings in this order: exact musical meaning, valid metric and
tuplet structure, readable beats and syncopations, contextual consistency, then
compactness. Use distinct rules for notes and rests, including whole-measure rests.
Do not blindly minimize symbol count or split every note at every beat.
Within valid binary silent spans, choose the smallest complete rest decomposition
instead of greedy per-symbol filling. Keep strong metric/tuplet boundaries and
explicit note durations. Weak rest alignment is a preference, not a reason to
create chains of 32nd/64th rests. Never round away a fractional musical interval.

Preserve `Linear`, `Hands / feet`, and `Drums / cymbals` profiles and manual stem/beam
overrides. Resolve incompatible simultaneous rhythms or explicit durations without
collapsing away their meaning. Keep notation settings persistent and undoable where
appropriate; maintain compatible loading of older projects and explicit migrations.

At a simultaneous attack, group by the actual engraved end, not by whether the
duration is explicit. Automatic percussion members may adopt a shorter fixed
member's value; never overwrite another explicit value. This avoids artificial
auxiliary voices when editing one chord member. Derive every grid-drag preview,
including a single note, from the pointer-down snapshot; returning to the original
cell restores positions and entered rests. For automatic notes it also restores
the notation plan; previously fixed MIDI values become automatic per the policy
above. Do not trim
unselected explicit notes as a side effect of passing through them during drag.

Screen, Pages, and PDF must agree musically, although layout may differ. Coordinate
mapping for selection, hit-testing, and playhead movement must match the rendered
view, including non-proportional notation spacing.

Notes and entered rests must not occupy the same instrument interval. Editing
clips overlapping rests while preserving their silent tails and Undo history;
notation also resolves legacy conflicts using exact positions without rewriting
loaded source events. Independent voices may legitimately contain a rest and
another instrument's note at the same time: do not globally hide such rests.
Use the shared cached screen/PDF rest layout to prevent visual overlap with
noteheads, flags, stems and beams. All rests of a notation voice in a measure
must share one horizontal baseline. Resolve collisions for the complete row
with ordered horizontal placement; never move individual rests vertically.
The dot toolbar control is a centered geometric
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
After recognising attack groups, also consider isolated explicit triplet values
in compatible local spans (e.g. nt.ost starts with an explicit 160-tick hi-hat).
Preserve exact values and the larger recognised groups; never spell that 160 as
tied binary 120+30+10 crumbs or silently replace it with 240. Keep opening tuplets
and visible tempo labels from overlapping. The original nt.ost is a regression
fixture in test/fixtures/nt_duration_regression.ost.
The later user clarification explicitly requests the straight nt reference.
Restore all its written-duration flags through the undoable automatic-duration
command (or the supplied nt-restored.ost), retaining its event gates. This is a
user-authorized recovery, not an implicit import migration. Auxiliary notation
lanes retain their profile's stem direction; inactive leading/trailing padding
uses nonprinting spacers, while actual internal silence remains printed.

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

## Authored rest input

Bars without note attacks are blank by default. Print only authored rests there;
retain inferred silent coverage as nonprinting spacers, without automatic
leading/trailing rest chains or whole-measure glyphs. This rule applies to the
shared screen/PDF plan. Once the bar contains notes, retain ordinary rhythmic
silence spelling. With rest input active, plain Up/Down do not change instruments;
Shift+Up/Down still changes input duration. Rest-only bars use the central rest row.
Authored rests are score symbols: their instrument anchor chooses a voice, not
visibility in the grid rail. Score projection retains them without adding kit
rows; only the explicit playback category filter may hide them. Cache projection
by both visible hit instruments and playback category. Returning from duration
or Rest controls restores the active score-input focus/position, never a hidden
score or a modal's background. Duration changes resnap the ghost and W destination
together. Tests cover full bars of eighth/sixteenth rests on non-kit anchors.

R toggles score rest input without converting selected notes; W inserts at the
preview and Q removes. Plain V is not an insertion shortcut; preserve Ctrl+V.
The dock Rest command converts selected notes even when rest input is already on.
Keep each selected written value and its physical instrument. Adjacent authored
rests must not be compacted into inferred silence or a whole-measure rest.
StaffToken.restSourceIds distinguishes authored rests from inferred silence and
maps combined chord-rest glyphs back to their sources. Identical rests in one
profile share a glyph; another voicing may split them without losing sources.
Use the shared screen/PDF rest layout; independent profiles have separate rows.
StaffRest currently stores integer ticks: reject fractional conversions atomically
rather than rounding or deleting attacks without a representable explicit rest.
Regression coverage: entered_rests_test.dart and score_rest_input_test.dart.

## Manual Linear stem buttons

Manual stem buttons are enabled only in Linear. New commands store nullable
linearStemDirection separately from legacy stemDirection; other profiles ignore
the new field and retain their established rendering. Null preserves legacy
behaviour; automatic explicitly resets a Linear column. Notes sharing one stem
column turn together. Resolve manual Linear directions after rhythmic analysis,
partition existing beam links where directions differ, and retain beam levels
within each fragment. Never change tokens, durations, rests, tuplet membership,
source IDs, MIDI timing or voicing allocation to implement a stem flip. Screen,
hit-testing, rest collision layout and PDF use NotationVoice.directions.
Overrides persist in JSON v21 and SQLite schema 30 (nullable migration).

## Explicit triplets, Triplet Feel and manual ties

These are independent commands. Make triplet changes selected onsets and written
durations by 2:3 about the first attack, in complete groups of three equally
spaced straight attacks, or two successive attacks with a final triplet rest.
Simultaneous selected members move together. The shared tuplet plan supplies
the missing third member as silence; never insert a fake source hit or overwrite
an unselected event there. Reject incompatible selections and collisions atomically. Instrument-scoped
TupletHint metadata forces interpretation even when automatic detection is off.
Recalculate selection/loop bounds after moving attacks.

TripletFeel is an inherited measure marker, separate from input GridMode and
stored event times. The six modes use 2:1, 3:1 and 1:3 binary pair interpretation
at eighth/sixteenth level; none cancels inheritance. Multi-measure application
restores the prior effective feel after the selected range. RhythmicPerformance
is the shared cached monotonic timing map for real-time scheduling, playhead,
tempo changes and PCM export. Pairs intersecting true tuplets stay unchanged.

DrumNote.tieToNext links contiguous attacks of the same instrument; invalid or
stale links are ignored, never used to suppress unrelated hits. Rolls and
receiving grace groups cannot be tied. The first sample decays naturally;
continuations do not retrigger samples or choke a hi-hat. Screen and PDF share
manualTieCurves; fragmented systems receive the full tieContext to draw both
continuation stubs. Commands, clipboard and duplication preserve metadata.
JSON v22 and SQLite schema 31 store these additions with backward defaults.


## Reversible selected-note flams

The notation dock's flam button is a two-state toggle. One ordinary selected hit
gets one grace stroke; pressing again removes it. Two selected ordinary hits in
one measure, with exact onsets at most 480 ticks (one eighth note) apart,
become one paired flam; pressing again restores both originals. The later
selected onset is the anchor; simultaneous hits use selection order. The
principal ID, position and rhythmic duration remain stable. GracePair retains
lossless ordinary originals; restoring a moved/copied pair applies the
principal's position offset to both. Reject collisions, nested grace groups,
rolls and ties atomically. Clone recovery IDs on copy; never leave two
independent source attacks alongside the new flam.
The note Technique menu offers ordinary flams only for snare/tom families; the
explicit dock pair command accepts all instrument families. JSON v23 and the
existing SQLite grace-group JSON column preserve the pair. Older optional Flam
placement values are ignored on load and are no longer written.

The flam dock button uses the same exact-distance predicate to dim and disable
ineligible selections silently; the command retains its defensive timing guard.


## Sticking assignment modal

Sticking is assigned through the context-menu Sticking command in the grid,
focused staff, Sheet and Pages. Do not reintroduce the left-dock sticking mode.
Capture all stable note IDs in the context-clicked measure when opening; the
modal always starts with no internal selection, independent of the editor's
selection. Click selects, Ctrl/Meta adds or removes, Shift selects an ordered
range and a drag selects note heads using StaffPainter geometry. Provide all,
none and instrument selection. Do not infer selected objects from time ranges.
The sole staff uses full measure context and exact shared engraving; never add
a duplicate preview. Pattern commands operate only on internal selection and
draft assignments survive selection changes. Click a selected badge to cycle
R/L/clear; kick uses K/clear and pedal hi-hat F/clear. K/F never advance a hand
pattern. Opening or selecting alone must not assign any marks. Clear selected
and clear all are distinct draft operations. Persist K/F as StickingHand.kick /
foot in the existing nullable sticking field; screen and PDF use its label.
Cancel/close must not alter the project. Apply changes in one undo step, reject
stale IDs atomically and preserve all musical fields. No input-grid dependency.


## Physical instrument families

DrumKit.variants/familyId/variantId/defaultTechnique are the shared contract for
Hi-Hat (standard, half-open, open, pedal), Ride (standard, bell, choke), Snare
(standard, side stick, rimshot), Crash/Splash/China (standard, choke). Hi-hat is
the canonical closed instrument; closed-hi-hat is a compatible legacy alias.
Technique edits change physical instrumentId, keeping event IDs and exact timing.
Direct input on child rows has the same intrinsic technique and sample identity.
Stack offers only normal/accent and has no technique or expand command.
EditorState stores ordered family visibility and view-only expanded family IDs;
expansion must not mutate music, notation, scheduling, history or persisted kit.
Grid row lookup/hit testing uses exact physical variants when expanded and folds
all family members when collapsed. Horizontal moves in collapsed rows preserve
the source variant. Row drags reorder whole families. Clearing an expanded row
only clears that variant; deleting a collapsed row removes the complete family.
Opening legacy projects canonicalizes technique-only notes while preserving IDs,
timing and unrelated note references. If conversion would merge occupied physical
cells or invalidate an articulation, preserve the original legacy notes instead
of dropping/coalescing attacks. Legacy row projection still resolves their variant.
Screen/PDF, MIDI pitch, samples and family mix inheritance share these definitions.
Do not fold grace-note editing into this feature; grace pair recovery stays intact.

Instrument family controls use independent single-click zones: the left 30%
arrow toggles expansion, while the right 70% opens fill actions. Only the arrow
zone glows on hover/focus, matching loop playback shadows; do not restore double
click expansion. Secondary click on either zone retains instrument actions.
Non-family rows retain a full-width action button; toms are not a grouped family.


The sequencer's minimum zoom is a viewport-dependent fit, independently for
both axes. Fit width uses all displayed measures; fit height excludes the ruler
and divides the remaining height over the current displayed instrument rows.
Never multiply an already-fitted size below its fit boundary. ViewportZoom keeps
a fitted axis fitted after resize or family/measure changes. Zoom above the
boundary keeps normal scrolling and the existing horizontal pointer anchor.
InstrumentRail and grid use the same row geometry; no visual-only stretching.

Only the primary family row has an expansion arrow and expansion hit target.
Child variant rows retain label indentation and fill/context actions, without
arrows or an invisible collapse target. Collapse through the primary row.


## Measured rolls

First Roll click adds one slash without merging ordinary source values.
Quarter/longer slash steps are 480/240/120 ticks; eighth steps 240/120/60;
sixteenth steps 120/60 (cycle 1->2->1); 32nd only 60 (one slash).
Each slash doubles the rate, with a written 64th-note ceiling. Preserve the
written base in RollSpec.writtenDurationTicks, including tuplet scaling.
When applying to inferred notes, freeze the visible token length rather than
reinterpreting the much shorter input gate. Undo restores that gate.
Explicit duration edits reset density automatically, including dotted values.
Two selected contiguous straight 60-tick hits of the same instrument/technique
may compress into one explicit 120-tick one-slash source. Keep sourcePair
snapshots and relative velocities for lossless removal/Undo/save/load. Never
compress isolated 64ths or incompatible articulations, tuplets or grace groups.
Roll menu on secondary click contains compact/expanded and removal only.
Grid paints exact derived onsets as small diamonds; hit-testing maps them to the
parent. Clicking a derived diamond selects, never deletes or inserts a hit.
The Web Audio loop scheduler tests the actual event time against its preparation
horizon, not a grace principal's later anchor. Anchor still controls loop ownership
and cutoff. This prevents the first drag stroke being dropped at low tempos.

RollSpec stores relative slashes, writtenDurationTicks and
expanded presentation, never a fixed attack count. strokePositions uses exact
MusicalPosition offsets strictly before the source end; partial final intervals
are clipped, not redistributed. Tempo changes seconds only. All instrument
families may use measured rolls. Source IDs and attack positions remain unchanged by density/display commands;
only explicit 64th-pair compression reduces source count. The measured-roll tool
excludes unmeasured rolls and legacy counted-roll migration. The Rudiments
catalogue separately supports RollKind.buzz as requested by the user.
Canvas and SVG/PDF reuse StaffOrnamentLayout.rollStrokes unchanged, including
stemless whole-note ornaments. Secondary click offers compact/expanded and remove; primary click cycles
allowed densities. Expanded notation uses transient unique IDs during analysis and restores
source-ID mappings for selection/loops. Coincident same-instrument attacks retain
compact engraving to avoid inventing duplicate heads. Both playback paths consume
the same RollSpec offsets. JSON/database roll payloads store slashes/expanded/writtenDuration and optional sourcePair.
Tests: roll_spec, measured_roll_tools, measured_roll_render and ornament_layout.

## Drag grace groups

Drag is two preliminary grace attacks (80/160 ticks before the principal: two
32nd-triplet steps at PPQ 960), not
an additional measured roll. GraceGroupKind owns the stroke count and spacing.
Dragging either small grid diamond moves both drag strokes to the destination
instrument, preserving their relative timing and the principal. One Undo restores
the pair; ordinary flam strokes remain independently movable. The dock
places Drag, Flam and the unchanged Double-stroke roll under ARTICULATION & GRACE.
One selected note toggles Drag; two ordinary hits within one eighth use the same
lossless join -> reverse -> restore contract as paired flams. Switching flam/drag
preserves pair originals and current roles. Screen and PDF beam drag's two small
sixteenth grace notes; do not change main rhythmic grouping. Persist the kind in
the existing grace-group JSON in .ost and SQLite. Technique-menu restrictions
remain snare/tom; this feature does not expand those restrictions.


## Triplet button and ruler-local input grids

The dock retains Make triplet, Triplet Feel and Tie as independent commands.
Make triplet converts selected notes musically; it is not a local-grid control.
Plain right-click on the sequencer ruler opens local-grid settings for the clicked
pulse. No B modifier or drag-selection is required. Presets: 3:2, 5:4, 6:4, 7:4,
9:8 and custom N:M. The target applies to all instruments.
The ordinary Grid control adjusts subdivision inside the target group, subject
to that group's supported minimum resolution; Mode affects only the global grid
and never the local group's points. The ratio menu can remove a local grid while
preserving music, but has no separate Local subdivision control. The target is
independent of note selection and loop selection. Existing note context menus
remain unchanged. Any ruler-drag selection used for loop or musical tuplet
commands is a separate interaction from this right-click input-grid target.

Shared TupletGrid points drive ruler ticks, hit-testing, keyboard and pointer
entry so ruler marks and grid cells remain aligned within local groups.
Do not paint ratio captions (for example `5:4` or `6:4`) inside the first
sequencer cell of a local input-grid region; show the selected ratio in its
context menu and represent the region on the grid with its subdivision marks.

NotationSettings.inputGrids saves input geometry separately from tuplets. Creating,
changing and deleting these regions never moves existing notes, changes their
gates, generates rests or reinterprets existing notation. New or genuinely moved
notes entered on local points receive member-ID-scoped musical TupletHint metadata;
engraving consumes that metadata and actual events, never inputGrids. Empty input
grid regions must not create musical tuplet/rest tokens or change staff height.
Shared TupletGrid points drive painting, hit-testing, keyboard and pointer entry.
Exact MusicalPosition is mandatory, including septuplet positions and durations.

Portable v25 persists inputGrids; v24 and earlier still load. Existing SQLite
notation JSON needs no migration. TupletHint defaults remain legacy 3:2. Preserve
previously created explicit N:M notes and old local grids on load; don't quantize
or erase music as part of the UI rollback. Retiring an old local grid retains
member-scoped musical interpretation so later ordinary notes don't inherit it.
Portable retained member IDs use note ordinals because imports regenerate IDs;
clipboard and measure/section copies remap them.

Input regions fit each measure and do not overlap. Independent musical groups
with disjoint saved members can coexist; input geometry itself has no nesting.
Custom N=2..32, M=1..32 and supported written bases whole through 64th. Local
refinement must stay within supported written glyph resolution. Screen/PDF share
StaffRhythm and TupletBracketLayout; only actual musical groups reserve notation
space. Keep prior voicing/stem, grace, rest, loop and playback contracts intact.

Explicit groups must not become permanent voices merely because their saved
member-ID scopes differ. Sequential 5:4 / 3:2 / straight passages share the
ordinary voice for their voicing profile. StaffRhythm._requiresIndependentLanes
reserves the partition path for concurrent incompatible material in the same
profile; aligned equal-ratio groups can form chords and deduplicate their shared
bracket. Keep genuine overlapping polyrhythms independent. Regressions are in
sequential_tuplet_voicing_test.dart and local_tuplets_render_test.dart.

Grid refinement uses the group's written base value divided by the chosen straight
Grid value, clamped to at least one part per original group member. Supported
refinements are powers of two up to the whole/64th written-value limit. Compare
that limit in written values, not performed ticks: 5:4 sixteenths refined to
written 64ths legitimately have 48-tick performed steps, and 3:2 eighths refined
to written 64ths have 40-tick steps. Changing Mode must not change this refinement.
NotationGeometry.pointsForRuler shares the cached exact row points with ruler
painting and hover hit-testing. Ratio configuration menus remain open until an
explicit choice, outside click or Escape; don't enable leave-to-close there.

Drag grace hits use the principal hit's velocity and the same baseline playback
gain as ordinary hits. Lower drag grace stems point down when all their heads
are in the lower staff half; screen and PDF share this decision. Do not flip the
main voice as a side effect.


## Rudiments catalogue

Home's Rudiments route is a separate reference workspace, not an editor tab.
Keep the 40 authored definitions (15/4/11/10 families) independent of input Grid
and user projects. Use StaffPainter/StaffRhythm, existing flam/drag groups and
WebAudioEngine/PlaybackPreparation. Open copy creates a new project identity;
viewing, tempo and handedness changes never modify working editor tabs.
GraceHit.sticking labels small strokes; GraceGroup.gainScale=.5 is educational
quiet-grace dynamics. Null retains the editor's established defaults. Persist
these optional fields and RollKind in portable/SQLite JSON and preserve them
through copies and grace movement.
Buzz uses the bundled Bravura E22A glyph and decaying nonuniform rebound timing,
not measured slashes; do not expand it as measured notation or silently cycle it
into a double-stroke roll. Different roll kinds must not share an ornament stem.
Playback changes repaint only the playhead via a notifier. Dispose/Back stops
transport and cancels pending preparation. Tests: rudiment_catalog_test,
rudiments_screen_test, and the existing Home/roll/drag suites. Source and adopted
musical conventions are documented in docs/RUDIMENTS.md.
