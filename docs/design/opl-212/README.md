# OPL-212: the bar of a lesson, clear at first glance, and ink that feels the tilt

A continuation of the OPL-210 prototype. The owner chose two inks. Third round: a full bar keeps two air bubbles, so it moves too, and the inks meet at a clear edge with a hair-thin line. The page opens on the versions side by side, one tilt for all. "Try it in the app" opens the chosen bar on a live phone.

## Files

- `vessel.js`: everything new. The numbers for development are in `TANK`, then the drawing, the words under the bar, the screens, the comparison page. Everything under `old` or `kind` 1 and 2 is the first two rounds, kept only to compare: do not port it.
- `app.css`: the block "OPL-212" at the end. Four new tokens: `--ink-learned`, `--ink-started`, `--hollow` (the empty glass), `--air` (the skin of a bubble).
- `ink.js`, `flow.js`: the tubes read the same pull as the blots (`Ink.aim`), and so does the waiting bar (`WAIT.lean`).

## The rule

One bar, one meaning: the length of the ink is the share of the words, the empty glass is what is left. The dark ink on the left is what is learned, the lighter ink after it is the rest of the covered words.

- **All words covered or learned:** the ink fills the whole tube, no air at the top or at the right end, at any tilt. A full tube has no surface to move, so it keeps two air bubbles.
- **The bubbles** (`TANK.bubble`) are only in a full tube and always inside the ink. At rest they are in the middle of the longer ink, never on the border. On a tilt they float to the higher end, the big one ahead or pushing the small one. The highlight on the glass fades where they pass.
- **A full tube has no outline:** it fades out as the ink fills the tube, or it looks like a gap at the edge.
- **Words left, even one:** the ink is 74% of the height deep and stops at least half a height before the right end.
- **The border:** the colour changes at once along a round, leaning edge. On it lies a line of the empty glass colour, `TANK.edge` of the height thick in the middle (1.2 pt in the list, 1.7 pt on the lesson screen), thinning out to nothing at both ends. The middle of the edge stays where the share is, at any tilt.
- The last word fills the tube smoothly, with the same spring as the length.

The line under the bar is the same in the list and on the lesson screen. Each number has a dot of its ink, so the line explains the bar.

## Tilt

- The tilt moves the surface and leans the edge. The area of the ink on the picture stays the same within 0.5%, the middle of the edge moves by 3% of the bar at most. The middle of the edge between the two inks does not move at all.
- The edge never reaches the end of the tube while there are words left.
- The zero is the way the phone is held, the same as for the blots. After five seconds without movement the ink levels off.
- Reduce Motion or no sensor: the ink stands still, the picture says the same.

## Smooth lists

- One sensor and one clock for all bars, as for the blots. The clock stops when the ink is at rest.
- While the page scrolls the ink stands, and only the bars on the screen are drawn.
