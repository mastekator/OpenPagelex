# OPL-111: options in one column do not move after an answer

A continuation of the OPL-95 prototype. The page opens with a question whose options stand in one column. Answer by hand, or use the buttons beside the phone. "Before / After" shows the column of the app today and the new one.

## The mark

"Your answer" and "Correct answer" leave the row and sit on its upper border, as a small tag cut from the same ink as the outline. The gap between rows and the upper padding hold the space for it before the answer too, so nothing moves.

| What | Value |
|---|---|
| Row | at least 60 pt high (was 64); 84 for short words at large text, as now. Padding: 16 at the sides, 12 below, above `max(12, tag / 2 + 4)` |
| Gap between rows | `max(16, tag / 2 + 4)` |
| Tag | text `foot`, weight 600, grows up to 28 pt and stops; height = 1.3 x text + 4 (22 at the regular size); radius `12 10 13 9`; padding 7 before the icon, 10 after the text, 4 between |
| Place | 20 from the leading edge in the direction of the app language; its middle is 2 pt below the outer edge of the row |
| Colours | right: `on-good` with `good` text; wrong: `on-bad` with `bad` text. The same pair as the "Next" button |
| Right answer picked | a tag with the tick only. The panel already says "Correct!" |
| Pale row | the border below becomes 2 pt instead of 6, the padding below grows by 4: the height stays |
| No room for the words | the words go, the icon stays, a screen reader still reads them. Does not happen in Russian and English down to 320 pt |

The tag lies above the row, outside its clip, so the colour that spreads from the finger (OPL-109) never covers it. The tag is there at once and does not move, only the tick is drawn, 0.34 s. Reduce Motion: no drawing.
Screen reader: one element per row, first the word, then the mark. The tick alone is read as "Correct answer".

## How far the page scrolls after an answer: `restAt` in `screens.js`

1. By the empty space above the question (8 pt here), if the page does not fit at all.
2. Further, if a marked row would stay under the "Next" button: until it is 8 pt above it.
3. Further, only when the text is larger than 1.3 (`ASK_KEEPS`): until the title of the panel is visible.
4. Never so far that the tag of the right answer is closer than 8 pt to the top bar.

The rest of the panel is read by scrolling; the text fades above the button.

Measured in the prototype, 320 cases: 393x852, 375x667, 320x693, 320x568; text from 1 to 3.1; four sets of words; the right answer second and last. No row moved.
The question stays whole up to 1.24 at 393 pt. It may leave from 1.35 (1.24 is the second step above the regular size). At 320 pt and the regular size up to 29 pt of its top may go when the right answer is the last one and the options are long; on 320x568 more.

The 2x2 grid did not change.

## Files

- `screens.js`: screens and copy as `T(english, russian)` pairs. The column: `COL`, `choice`, `restAt`. Screens `col-...`, `colr-...`, `coll-...`, `cola-...`.
- `app.css`: the block "OPL-111" at the end. `tokens.css`: values, no new ones.
- `flow.js`, `ink.js`: the ink of OPL-95. `sound.js`, `sounds/`: OPL-83.
- `fonts/`: SIL Open Font License (`OFL.txt`).

The viewer panel at the top is not part of the design. All words are invented examples.
