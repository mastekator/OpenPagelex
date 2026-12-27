# OPL-121: the answer is seen whole, options in one column

A continuation of the OPL-116 prototype. The page opens with a question; answer by hand or use the panel beside the phone: before / after, state, direction, place of the right answer, length of the options. The size of the phone (393x852, 375x667, 320x568) is in the bar at the top.

**The 2x2 grid did not change.** Questions with a sentence (OPL-116) keep their panel for now.

## The rule

The panel shows only what is not visible above it.

| Direction | Above | In the panel |
|---|---|---|
| Recognize | word and speaker in the card, one translation in the right row | the other translations, the note |
| Listen | the same: after the answer the word and the speaker replace the big button in the card | the other translations, the note |
| Recall | all translations in the card, the word in the right row | the speaker beside the title, the note |

When the word of the card does not stay in sight (small phone, large text), the panel is **full**: title, word with its speaker, all translations, note. A screen reader always gets the full text in the old order.

## Numbers

| What | Was | Now |
|---|---|---|
| Card to the first row | 24 | 16 |
| Padding under the text of a row | 12 (pale 16) | 10 (pale 14), before the answer too |
| "Play" button in Listen | 74 | 60; the card keeps the height of the taller of its two contents |
| Word of the card longer than 24 characters | 24 pt | 20 pt |
| Last row to the title | 86 | 28 = 12 empty + 8 wave + 8 padding |
| Wave | 26 | `min(26, 8 + free)` |
| Blot | 112 | `min(80, 72 + free)`, its lower edge is 60 below the edge of the panel, right 16 |
| Title row | - | at least 44 high, 84 empty at the right for the blot; "We'll ask again" stands on the same line if it fits, in Recall always below |
| Panel to "Next" | 8 + 8 | the same |

`free` is the space between the last row and the panel beyond 20 pt. Text never depends on it.

## How far the page moves: `restAt121`

1. Everything fits: not at all.
2. By what is missing, but the word of the card stays at least 12 below the bar. The label above the word may leave, it fades out in 0.2 s.
3. Not enough: until the marked rows are 8 above "Next" and the first line after the title is 32 above it. The mark of the right answer never comes closer than about 5 to the bar.

The page moves together with the panel, 420 ms, the same curve. Rows never change their height or the distance to each other.

More below: the text fades over 36 pt above "Next", and the tag "More" stands at the end of the line, 12 above the button. Height and font of the tag are those of OPL-111, its touch area is 44. A tap scrolls to the end; at the end it disappears. It is hidden from a screen reader.

Before the answer: if the options do not fit, the blot hides behind the button first, 50 wide, and comes out from there after the answer.

## Measured

393x852, regular text, options up to two lines, two languages, 432 states (three directions, four places, every wrong option, "I don't know", Russian and English): everything is visible, no row moved. The label of the card leaves only when all four options have two lines.

## Files

- `screens.js`: `slim` (the panel), `LEN121` (sample data), `restAt121`, `roomy`; screens `cq-`, `cr-`, `cl-`.
- `app.css`: the block "OPL-121" at the end. No new tokens.
- `fonts/`: SIL Open Font License (`OFL.txt`).

The viewer panel is not part of the design. All words are invented examples.
