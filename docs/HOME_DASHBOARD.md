# Home dashboard

Implemented in GRAPHBEAT. Home is the initial surface; the editor workspace is created lazily and retained when returning Home. The logo stops active playback and returns to Home from editor and tools. Editor resumes existing tabs; Create New Project creates an empty Untitled. Practice uses the active project or asks for material through the existing library.

## Assets and layout

The background `assets/branding/home-drums-clean.png` is generated from scratch, using the original dashboard only as a composition reference. It contains no baked-in UI or grid. Per the final user correction it has no hi-hat or extra right floor tom; the main crash has its own independent stand. A subtle grid is painted once as a separate native layer.

`assets/branding/logo-transparent.png` reproduces the existing project mark with a real PNG alpha channel. The four mode icons and footer ornament are original Flutter CustomPainter vectors: score/pencil, pendulum metronome, listening ear and a minimal drum kit. No image fragments from the old mockup remain in the runtime UI. Built-in image_gen prompts and source references are recorded in `assets/branding/home-assets.prompts.json`.

Home reads the same StudioPalette theme extension as the editor. Background, panels, labels, borders, glyphs and hover feedback use those common roles, including the gentle warm grey tint on the photo.

Desktop uses the reference composition with a fitted viewport canvas, expanding available logical width/height for wide or tall windows. The sidebar stays at the left edge. Recent Projects ends on the same baseline as the four mode cards. Portrait compact windows use a separate compact composition. Home has no scrollables: all primary controls remain on screen. Recent history is bounded (six entries on desktop, one in portrait); See all opens the full library, whose existing dialogs may scroll.

The fitted canvas must receive tight viewport constraints (`Positioned.fill`), including when the window is larger than the reference. A loose centering parent otherwise retains the original 1672 x 941 size and leaves the sidebar floating inside a fullscreen window. The footer now ends 24 logical units from the lower edge; cards and Recent Projects share the lower baseline after the same downward adjustment. Fullscreen regression checks cover 1920 x 1080 and 2560 x 1440 in addition to compact windows.

Agreed functional differences: Editor / Metronome / Rhythm Trainer / Practice Mode cards; one Recent Projects panel without Quick Actions; no simulated window controls. Recent Projects contains real saved projects ordered by persisted last-opened time. Existing open tabs are activated rather than duplicated.

## State and settings

Studio navigation is separate from project state. Inactive editors exclude focus/tickers and do not receive active editor gestures. Tools use the root provider container so Settings and Rhythm Trainer share existing MIDI device calibration. Calibration remains per input; no new MIDI timing or notation engine is introduced.

Library and import reuse ProjectActions. Save completion invalidates Home project data. Deleting a saved copy follows the existing confirmation flow and leaves open editor data available. Templates use the existing project template factory.

## Validation

Current Home/library widget checks: 11 passed, including no-scroll and aligned-baseline checks at 1280 x 600, 390 x 568 and 844 x 390. Earlier local tuplet checks also passed. Flutter analyze: no issues. Release web build and browser checks cover first startup, create/resume, saved recent history, templates, tool launch/return and compact navigation/library at 390 × 568 and 844 × 390. Desktop was compared at the reference dimensions and the default 1280 × 720 viewport.

The earlier full-suite run had two remaining failures unrelated to Home: drum-head reference glyph expectation and the sequencer ruler-loop drag expectation. The compact library failure observed during that run was corrected and its targeted regression passes.

A fresh-origin release check passed on both localhost:5174 and 127.0.0.1:5174. The older localhost:5173 IAB profile reported a null-check error while opening its library; its existing cache/database was left intact. The original 127.0.0.1:5173 profile also kept serving the preceding build after reloads. The isolated preview on port 5174 avoids confusing those profile states with the final build, but does not repair the old profile's storage error.
