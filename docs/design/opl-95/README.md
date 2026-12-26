# OPL-95: fluid controls, the interface is made of the same ink as the blots

A continuation of the OPL-92 prototype. The page opens with the waiting bar of today beside three kinds of ink. Tap one to choose it for the screens.
The panel beside the phone plays every control once; "Before / After" switches the whole prototype between the app of today and the ink.
"Table" in the viewer panel lists every kind of element: what flows, what already flows, what stays still and why, and the order of work.

## Rules

1. A control moves only while it waits, changes or is touched. At rest its shape is exactly the old one. Only blots are alive at rest.
2. The action happens at once, the ink catches up. The touch area does not change.
3. Text, fields, lists and windows with a question never move.
4. Reduce Motion: no flow at all. Waiting ink lies in the middle and changes its brightness, everything else jumps to its final shape.
5. Colour of the ink in tubes: `link` (the blue of the main blot and of every choice), in the light and in the dark theme. Contrast with the empty tube:
   3.9:1 and 4.6:1. On a dark card the empty tube is `bg`, not `track`, or it is lost. One new token, `gloss`: the soft light on the surface.

## How it is built: `flow.js`

One canvas per control, one clock, springs and the 1/240 s step from `ink.js`. No blur, no filters, no images. All numbers are at the top of the file.
Flutter: `CustomPainter`, one `Ticker` per control that stops when the control calms down, a `RepaintBoundary` around it. No new packages.

| Class | Control | How it works |
|---|---|---|
| `Slosh` | waiting bar | A row of 24 to 72 columns. Each has a height and the ink runs between neighbours, so nothing is lost. The tube is tilted left and right by a sine; friction and a thin film on the bottom make the ink thick. A full tube pushes back, that is how it climbs the wall. `LUMP` turns the heights into a lump with a round edge and a film behind it, with one short light, as on a blot |
| `Fill` | progress of a session, download | The edge is a spring. A portion of new ink (`swell`) runs through the tube first, then the edge moves on and stretches with its speed (`reach`). While words are on their way the edge reaches for them |
| `Ring` | waiting for the voice, small waiting signs | One drop on a circle, 1.15 s a turn, up to three times quicker down than up. The empty ring stays visible |
| `Drop` | tabs, bottom menu, knob of the switch | Two edges on two springs: the front one is quick, the back one is slow. Longer than at rest: a heavy head and a thin tail. Shorter: a little fatter |
| `Switch` | switch | `Drop` plus ink that follows the knob |
| `Spill` | answer options, card with a choice | 28 points run from the finger to the borders, each at its own pace, neighbours hold together. Then the ordinary background takes over |
| `Rise` | panel from below | The panel is a spring, its upper edge is pushed by the end of the braking: up to 6 pt, then flat |
| `Skin` in `ink.js` | big buttons and answer options | The edge that gives way under the finger, as on Today. Now also with an outline and with any bottom |

The waiting bar has three sets of numbers in `WAIT`: `calm`, `thick` (recommended), `wide`. The bar gets taller: 12, 20 or 28 pt.

The progress of a session changes its meaning a little: question 6 of 24 opens with 5 parts full, the sixth arrives after the answer. The first question shows one drop.

Tilt for the waiting bar is an extra idea, off by default: the button "Tilt moves the ink".

Cost in Chrome on a Mac: 0.05 to 0.25 ms a frame on average (the largest: three waiting bars at once), 95% up to 0.3 ms, the longest 1.2 ms. The limit for 120 fps is 8 ms. Not measured on an iPhone.

## Files

- `flow.js`: the ink inside the controls. `ink.js`: the blots and the big buttons. `table.js`: the table and the order of work.
- `tokens.css`: every visual value, the same names as in the theme file of the app. `app.css`: components.
- `screens.js`: screens and all copy as `T(english, russian)` pairs; `DEMOS` is the list in the panel.
- `sound.js`, `sounds/`: OPL-83. The download of audio (`dl-...`): OPL-92. Their descriptions are in the README of those branches and in the design documents.
- `fonts/`: SIL Open Font License (`OFL.txt`).

The viewer panel at the top is not part of the design: one screen, new ones, all screens, table, motion lab, theme, language, phone, text size, width.
The on-screen keyboard is a stand-in for the system one. All words, pages and names are invented.
