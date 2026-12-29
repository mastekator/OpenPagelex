# OPL-212: the bar of a lesson, clear at first glance, and ink that feels the tilt

A continuation of the OPL-210 prototype. The page opens on a comparison: three variants, five states, one tilt for all. "Try it in the app" opens the same variants on a live phone.

## Files

- `vessel.js`: everything new. The numbers for development are in `TANK`, then the drawing, the words under the bar, the screens, the comparison page.
- `app.css`: the block "OPL-212" at the end. Three new tokens: `--ink-learned`, `--ink-started`, `--hollow` (the empty glass).
- `ink.js`, `flow.js`: the tubes read the same pull as the blots (`Ink.aim`), and so does the waiting bar (`WAIT.lean`).

## The rule

One bar, one meaning: the length of the ink is the share of the words, the empty glass is what is left. The depth means nothing any more, it is the same everywhere.

| Variant | Ink |
|---|---|
| 1. One ink | covered words |
| 2. Two inks | learned words, then the rest of the covered ones |
| 3. Ten drops | each drop is a tenth of the words, the same two inks |

The line under the bar is the same in the list and on the lesson screen. In variants 2 and 3 each number has a dot of its ink, so the line explains the bar. It says "Covered 85 of 120, learned 20": "started" is the name of one level below, with another number.

## Tilt

- The tilt moves the surface and leans the edge. The area of the ink on the picture stays the same within 0.5%, the middle of the edge moves by 3% of the bar at most. The middle of the edge between the two inks does not move at all.
- The edge never reaches the end of the tube while there are words left.
- The zero is the way the phone is held, the same as for the blots. After five seconds without movement the ink levels off.
- Reduce Motion or no sensor: the ink stands still, the picture says the same.

## Smooth lists

- One sensor and one clock for all bars, as for the blots. The clock stops when the ink is at rest.
- While the page scrolls the ink stands, and only the bars on the screen are drawn.
