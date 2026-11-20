# Ruler-local grid controls

Make triplet remains in the tools dock alongside Triplet Feel and Tie. It
converts selected notes and playback timing using the existing musical command.
Local input grids are configured by plain right-clicking between two beat numbers on the sequencer ruler. No dragging is
required: between 1 and 2 targets exactly that metric pulse, between 2 and 3
targets the next one. The target is independent of musical selection and loops.
The popup stays open until an explicit action and offers 3:2, 5:4, 6:4, 7:4,
9:8, a custom N:M ratio and removal. No Local Subdivision submenu remains.

The existing Grid control refines only the targeted local region, while still
setting the ordinary input grid outside local regions. Refinement is calculated
from written values, not performed tick spacing. For a 5:4 region occupying one
quarter, Grid 1/16, 1/32 and 1/64 yield respectively 5, 10 and 20 points. For
3:2 in a quarter, Grid 1/8, 1/16, 1/32 and 1/64 yield 3, 6, 12 and 24 points.
Values coarser than the original group clamp to one point per member; finer
values clamp at supported written 64ths. The N:M ratio remains intact.
Mode affects only ordinary input outside local grids. New local regions also
use the straight Grid value independently of Mode.

NotationGeometry.pointsForRuler is the shared cached source for ruler painting
and hover hit-testing, derived from the same exact row points as cells. Saved
refinements remain powers of two (including x8/x16 where written values permit).
Existing notes, notation, gates and loop bounds are not quantized by Grid/Mode.
Portable v25 and SQLite notation JSON retain these region settings.

Verification covers right-click with no prior selection, no keyboard modifier, persistent menu behavior, pulse boundaries, restored Make triplet
button, preserved Tie/Triplet Feel, exact ruler/cell points, all preset ratios,
custom 7:1, coarser-value clamping, Mode independence, saving/reloading, and
changes limited to the targeted region. Logs are in build/b-ruler-grid-*.

Release-browser verification: secondary click created 5:4 in pulse 1 and 7:4 in pulse 2 without dragging. Grid 1/32 then 1/64 refined 5:4 to 10 then 20 points; Mode Triplet preserved it. Grid 1/4 clamped the targeted 7:4 to 7 points and retained the first region's subdivision. UI export confirmed start 0 / subdivision 4 and start 960 / subdivision 1. Screenshot and exported fixture: build/tuplet-review/b-grid-browser.*. Full suite: 408 passed; flutter analyze clean; release web build passed.

User correction: ruler right-click requires no modifier. Make triplet is restored as an independent selected-note conversion.
