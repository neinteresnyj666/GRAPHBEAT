# Editor structure sidebar

The Sequencer's focused-measure editor displays a fixed 220 px structure rail inside the existing grid frame. Sheet/Pages retain their bottom structure bar. Both views use `DrumPattern.sections`, the same `EditorController` commands, and the same full structure dialog. Rename/delete dialogs live in `editor_section_actions.dart`.

- Clicking a section browses its globally numbered measures without leaving the currently edited measure. Selecting a measure stops playback and changes both focused and selected measure.
- Previous/Next stay inside the browsed section and are disabled at its boundaries, or when the edited measure belongs to another section.
- The section list and four-column measure grid scroll independently. DOM wheel handling excludes this rail from instrument scrolling and grid zoom.
- Double-click renames; the context menu duplicates, deletes with the existing confirmation policy, or removes the boundary while preserving all musical events. Dragging a section reorders its actual measures through the existing command.
- Both add controls use the existing part form and insert after the browsed section. Clicking STRUCTURE opens the shared full editor.
- Structure mutations retain existing persistence and Undo/Redo. Removing a boundary changes only measure labels and merges into the previous section (the next section for the first block).

Validation: sidebar widget tests cover browsing without navigation, measure selection, bounded navigation, real section reordering and Undo, secondary-click actions, short layouts, and boundary removal preserving note identities. Existing editor/controller/grid gesture suites pass (77 tests total). Browser review used the in-app Chromium browser at 1695 x 925 with simulated mouse input, checking the focused rail, playback stop on navigation, and opening/cancelling the shared structure dialog. Visual evidence: `build/structure-review/sidebar.jpg`.

Measure buttons and the MEASURE heading open an explicit-dismiss context menu. Add inserts after the clicked measure and opens the inserted bar. Delete confirms populated measures, preserves the current edit when another bar is removed, and supports Undo. Selected measure buttons have a separate hover fill. Structure menus in both the sidebar and bottom bar opt out of pointer-leave dismissal; hover-driven note menus retain their prior policy. Persistent menu items acquire keyboard focus for Escape and keyboard navigation. Regression tests cover stationary/away pointer behavior, Escape, outside click, targeted add/delete, Undo, and selected-button hover.
