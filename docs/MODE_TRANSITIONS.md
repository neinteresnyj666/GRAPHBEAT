# Mode transitions

The visual design and background remain unchanged. Editor, Metronome, Rhythm Trainer and Practice use a shared center-reveal transition from Home; editor toolbar tools use the same route factory.

`StudioModeMotion` defines a 240 ms entrance and 180 ms exit. `StudioModeTransition` combines eased opacity with a centered scale from 0.975 to 1. It uses no translation, blur, clip animation or animated layout. The screen is a stable child inside a repaint boundary.

The visual entrance starts after the first layout so expensive screen construction cannot consume most of the incoming fade. Route status still controls closing and Navigator lifetime; listeners are removed at disposal. Reduced motion skips animation. Existing duplicate-open guards continue through `route.completed`.

Home/editor transitions retain the editor subtree and tab containers. Top-level keyed surface slots preserve the outgoing Home on the very first editor entry. Inactive surfaces reject pointer/focus input, suspend child tickers and go offstage after their fade. Home can release its widget tree while Flutter retains the photo in its image cache.

Validation: 15 targeted widget checks cover intermediate opening/closing states, first editor entry, centered geometry, mid-transition reversal, reduced motion, retained state and existing Home actions. `tool/prepare_motion_review.mjs` creates a disposable browser benchmark in build output; it is not part of the shipped app. Browser rAF statistics are main-thread scheduling indicators rather than GPU presentation measurements.

## Browser observations

Release CanvasKit build, Chromium 157 in the in-app browser, 1280 x 720, DPR 1, no deliberate CPU throttling, Flutter accessibility not enabled. Six-second windows contain the transition plus idle time; one sample per case, so this is a smoke comparison rather than a statistically robust performance claim. First opening means first Metronome entry after a page reload, with browser resources already cached.

| Case | Before rAF p95 / max, ms | After rAF p95 / max, ms |
| --- | --- | --- |
| First Metronome opening | 6.12 / 181.80 | 6.34 / 151.53 |
| Return Home | 6.12 / 18.19 | 11.49 / 12.99 |
| Repeated Metronome opening | 6.15 / 84.68 | 11.35 / 48.52 |

Peak intervals were lower in this sample, while p95 increased with the added fade/scale work. The first screen construction still has a noticeable scheduling peak; it is not claimed to meet a 60/120 Hz frame budget. Starting the visual clock after layout avoids spending the entrance animation on that construction. rAF does not establish physical GPU output or audio timing.

Browser checks covered Home to all four modes, return buttons/logo, Editor to Metronome, Escape back to the same two-bar project, and repeated entries. Raw observations are in the temporary `build/motion-before.json` and `build/motion-after.json` files. Musical editing, note data and the dashboard's visual design were not part of this change.
