# Studio navigation dock

The invisible 8 px strip at the right edge reveals a 60 px floating capsule
immediately on mouse entry, with no dwell timer. An open capsule
closes 400 ms after the pointer moves left, above or below it in the app.
Moving right beyond the viewport keeps it open until such a return.
Reveal uses only opacity and an 18 px slide
over 200 ms. Reduced motion reveals it immediately without animation.
The capsule overlays the workspace without changing score/grid constraints.
Labels follow the hovered button to its left, including in short viewports.

The trigger is the browser content viewport edge. An ordinary Web page cannot
observe passive hover over browser chrome or outside the window; screenX does
not grant global mouse tracking. In fullscreen the viewport reaches the screen
edge. Do not substitute pointer lock (which hides/captures the cursor) or infer
physical-edge contact from a page mouseleave event.

The dock is offered in every workspace except Home, including Editor and Rudiments.
Home has no dock trigger. Its destinations remain Home,
Editor, Metronome, Rhythm Trainer, Practice Mode and Rudiments.
The current destination has a quiet selected surface. Mode artwork is shared
with Home through StudioModeGlyph, rather than keeping a second icon set.

ProjectTabsHost owns one lazily populated set of retained StudioSurfaceTransition
slots. All existing Home/editor commands and dock entries use the same host.
Hidden workspaces exclude pointer input, keyboard focus and tickers. Practice
and Rudiments stop local audio and invalidate pending starts when deactivated;
the host stops editor/metronome/trainer transports on every surface change.
Returning never resumes audio implicitly. Metronome/rudiment keyboard focus is
restored on entry. Hidden trainer native Space capture is explicitly disabled.

Editor tabs remain mounted. Practice retains its settings for the same immutable
project snapshot; choosing another project or editing that source creates a new
practice snapshot. Rudiments retains selection, tempo and handedness. Practice
without an active editor project opens the existing library/material picker.
Home's logo can return to the previous workspace; workspace logos return Home.

Navigator modals suppress the edge trigger through ModalRoute.isCurrentOf.
Shared AppMenuAnchor and custom context overlays track their lifetimes with
MenuActivity, so opening a menu also cancels pending dock entry. Disposal releases
menu activity even when a workspace disappears; notifications defer safely if
disposal occurs during build. No editor musical data is changed by navigation.

Regression tests: studio_edge_dock_test (immediate mouse entry/exit, tooltip placement,
modal and overlay blocking, retained workspaces, keyboard handling, transport
reset, material picker, short viewport, reduced motion), plus existing Home,
mode transition, rudiment, library dropdown and instrument family menu suites.
VM tests cannot play Web Audio; actual playback stop is checked in the browser.

## Verification (2026-11-23)

- Analyzer clean; 26 widget regressions passed across the six suites above.
- Directional retention uses the panel's actual rendered bounds and a transparent
  viewport MouseRegion. Tests leave the viewport to the right, wait over one
  second, then return left/above/below and verify delayed closing in each case.
  Availability tests exclude only Home and include Editor and Rudiments.
- Release built and the verified GRAPHBEAT server restarted on port 5173.
  Served main.dart.js SHA-256 matches the final local release output.
- In-app Chromium browser, 1280×720: exercised all six destinations, retained
  tempo (123 BPM), keyboard Space after return, Practice Back to the same editor,
  and retained Single Stroke Roll / Left lead. Console error list was empty.
- Actual Web Audio starts stopped growing after Metronome → Rhythm Trainer
  (43 → 43) and Rudiments → Home (90 → 90), with no implicit restart on return.
- Final screenshot: build/review/studio-navigation-dock.png. The optional rAF
  probe did not retain a usable animation window; no FPS/p95 claim is made.
