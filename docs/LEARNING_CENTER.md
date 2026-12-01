# Learning Center

## Content ownership

The original USER_GUIDE.md is retained, including the user's existing edits.
The in-app source is assets/guide/catalog.json, assets/guide/{ru,en}/*.md and
assets/guide/lessons.json. Do not separately edit copied Help bullet lists.
The old Help entry delegates to the same Learning Center. Home has Learn,
workspace headers have Help, and F1 opens the current workspace topic.

The article renderer supports headings, paragraphs, bullet lists, emphasis,
inline keys and tables. No HTML, scripts, remote media or network AI is used.
Both languages are bundled. Search indexes headings, body text and curated
aliases (including kick/бочка, loop/луп/зациклить). Related links use article IDs.
The guide needs its bundled assets to have loaded; this is not a promise that an
uncached app can start without network connectivity.

## Editing an article

1. Keep the stable catalog ID; edit ru/ID.md and en/ID.md.
2. Update title/titleEn, keywords and related IDs in catalog.json as needed.
3. Use {{save}}, {{play}}, etc. for shortcut labels. StudioCommands supplies the
   same key definitions to actual editor handlers, PlatformShortcuts and articles.
   Keep focus context next to a binding: Space in a grid cell is not transport.
4. Verify the described interaction in the current app before updating verified.
5. Run learning_center_test. Export a readable combined snapshot with
   `python tool/export_learning_reference.py --output docs/LEARNING_REFERENCE.md`.
   The exporter never replaces USER_GUIDE.md implicitly.

Source reconciliation: replace the old left-panel sticking mode with the current
assignment modal; document hover instead of click for the dock; correct 6/8 to
two dotted-quarter count-in pulses. Remove obsolete teacher-note claims. The
guide distinguishes local input grids, musical triplets and Triplet Feel.

## Lessons

lessons.json defines stable lesson/step IDs, version, workspace, localized copy,
anchor and an evidence predicate. Existing editor, metronome, trainer and practice
screens run in a separate ProviderContainer; they are not mock interfaces.
Editor lessons observe real model state and use the exact NotationGeometry cell
rectangles for targets. Layout, scrolling and resizing re-resolve anchors. Missing
anchors offer recovery/Skip rather than highlighting a guessed pixel position.
New complex predicates need a tested LessonEvidence condition, not executable
scripts in the content. New UI elements can register a LearningTarget.

The nine routes cover first groove, selecting/moving, Sheet/Pages, structure,
notation/sticking, Loop, metronome, rhythm dictation and Practice. Advanced article
material (rolls, grace notes, tuplets, MIDI setup, export) remains searchable without
requiring completion of lessons. MIDI hardware is optional in the trainer lesson.

Next is enabled only by evidence; Skip is always available and recorded. A viewed
or skipped lesson is not a claim that the user mastered the skill. Lessons can be
minimized, exited, resumed or replayed. Bumping one lesson's version restarts only
that lesson. Changes to articles do not discard lesson progress.

## Safety and persistence

The host stops original transports and deactivates hidden workspace input/tickers
before opening a lesson. Editor, playback preferences, count-in, save marker,
metronome and dictation controllers are local to the demo container. No source tab
is edited, renamed or added to the library implicitly. The demo editor hides the
project-import/export menu. Explicit Save creates the demo's own library project;
its ID and save revision survive a resume. A successful save, not a button press,
completes the Save step. Normal library storage errors retain the unsaved state.

Progress, language, dismissal, skipped steps and demo snapshots use the separate
ostinato.learning.v1 local-storage key. A blocked/corrupt store recovers to usable
session-only progress. Reset changes only learning data. Demo trainer/practice
sessions never enter ordinary training history. Closing disposes demo transports
and restores the prior workspace without automatically restarting sound.

## Validation

learning_center_test covers catalog/link/translation consistency, current command
labels, search, responsive layouts, progress recovery, real grid click evidence,
resume and original-project isolation. The existing Home, dock, transition,
rudiment and menu tests guard the surrounding interface. Native VM tests cannot
validate Web Audio output; verify Play and stop on lesson exit in a browser build.

Browser review (2026-12-01, release build, 1280×720): RU/EN search, first-groove
resume after reload, actual grid keyboard input and pointer ruler-range selection,
tempo change, loop, explicit demo Save, completion and return were exercised.
The audit page observed three real sample starts for the three-hit groove; after
finishing an active loop the event count stayed at 11 through return to Home.
No browser console errors were captured. Targets reveal the real grid viewport
and row before the step, and observed playback remains satisfied after it stops.
Final release also verified a normal pointer click on Kick and the visible
Save-only toolbar button. Served main.dart.js matched the local release SHA-256.

The surrounding regression set passed 33 tests; the seven Learning Center tests
were rerun after the Save-only toolbar adjustment, with analyzer clean. The
separate existing score_rest_input_test has two baseline failures reproduced with
the pre-change ScoreView; it was left unchanged rather than altering rest input
as part of this feature. Hardware MIDI was not validated in this review.
