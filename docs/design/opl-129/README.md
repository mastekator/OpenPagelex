# OPL-129: a sentence stays in sight after the answer

A continuation of the OPL-140 prototype. The page opens with a "Recognize" question asked in a sentence. The panel beside the phone switches the state, the direction, the options, the length of the sentence and the place of the right answer.

## The rule: `restAt121`, `bars` in `run.js`

For every question with a sentence, options in a grid or in one column:

1. Everything fits: the page does not move.
2. It does not: the page moves exactly as far as needed, but the sentence stays at least 12 below the top bar. The row with the pink blot, the question and "Say" may leave. As soon as "Say" touches the bar, the whole row fades (0.2 s) and "Say" appears beside the title of the panel.
3. Still not enough: the sentence may come up to the edge of the bar, so that the title of the panel ends at least 16 above "Next". The rest is behind "More".
4. Not even that: the full panel of OPL-121 (word, "Say", every translation).

The place of "Say" is decided once, when the page has settled, not while the user scrolls. The fade above "Next" is 36 high, but never touches the title.

## The panel

- One column: title, the other translations, note. "We'll ask again" stands in the title row; when "Say" is there, it goes to the last line.
- Grid: title, every translation, note, "This word will come back" as the last line.
- Text over 1.3: "Sentence translation: ..." comes after the translations.

## Sizes

Options in a grid: 100, never lower. Card to the first option in one column: 16. Padding of a row in one column: as in OPL-121.

The mark of a level from OPL-140 is not shown on these questions.

---

# Earlier: OPL-140, levels of words, progress of a lesson, exercises in batches, words to fix

A continuation of the OPL-121 prototype. The page opens with the list of lessons; everything on the phone can be pressed. The panel beside the phone jumps to a state. "New ones" in the bar at the top shows all new screens in three parts, the same three parts as in development.

The idea: a word grows like ink. A dry outline, a drop, a blot with eyes, a happy blot. A lesson is ink in a glass tube: the better the words are remembered, the deeper it stands.

## Files

- `levels.js`: everything new. `Lv` (marks and the tube), `placeTag`, `growTag`, texts, screens, edge data, the panel beside the phone.
- `screens.js`: earlier screens. Changed: lesson, list of lessons, word, all done, the card of a question, results.
- `run.js`: the viewer (was the end of `screens.js`).
- `app.css`: the block "OPL-140" at the end. No new tokens.
- `fonts/`: SIL Open Font License (`OFL.txt`).

## Marks: `Lv`, box 32 x 32

A closed ring of 48 points: `r + tip * exp(-(a / .34)^2) + ray * cos(8a) + .3 * sin(2a + 1)`. Any two levels flow into each other: every number is interpolated.

| Level | r | tip | ray | y | Ink | Face |
|---|---|---|---|---|---|---|
| New | 7.4 | 5.6 | 0 | 19 | outline 2, dash 3.4 / 2.6 | none |
| Started | 7.4 | 5.6 | 0 | 19 | full | none |
| Growing | 11 | 1.4 | 0 | 17 | full | open eyes, a small smile |
| Learned | 12.6 | 0 | 1.9 | 16 | full | laughing |

Sizes: 30 in a list and in the tag, 26 small, 64 on the word. Grow with the text up to 1.5. Colours: ink `spark`, outline `line` (on `link-soft`: `ink2`), eyes `shine`, face `face`.

## Tube: `Lv.draw`

Counts in the order learned, growing, started, new. Length is the share of words, depth is the level: 1, 0.62, 0.3 of the height, soft slope between them. Ink lies at the bottom. The part of new words is empty glass (`line`, 1.5). At least 0.9 of the height is filled as soon as one word is started. 24 high in the lesson, 14 in the list.

## The tag after an answer: `placeTag`

1. On the lower edge of the question card, right 14, half on the card, half in the empty gap below.
2. If the card is off the screen or the label of the first row is in the way: in the title row of the panel, when the row does not get taller.
3. Otherwise on the line above "Next", at the left; the panel gets 28 more at the bottom.

After a mistake the tag says "Level: ...", after a correct answer only the name. No change of the level, no tag.

Measured against the same answers without the tag, 1584 states: on 393 x 852 with regular text the tag is always on the card, nothing moves, nothing more to scroll. In every state the tag is seen and covers no text.

## Large text (over 1.2)

- A result keeps only the main button at the bottom; "Finish" and the next batch go after the list, so the mistakes are seen.
- A sentence that stands above the bottom button ("That's all for today...") moves to the top of the page.
- The four levels: one row, then 2 x 2, then one column only when the card is narrower than 8 em.

"All done for today" follows OPL-142: its button, note and place of the pink blot.

## Motion

- The word grew after a correct answer: a drop of 14 leaves the blue blot after 220 ms, flies 420 ms on a curve (52 to the right, 24 up) past the text of the options, then the mark grows on a spring (180, 11).
- The level went down, or the first answer was a mistake: no drop, after 300 ms the mark flows to its new shape (90, 19), no sound.
- The tube flows to its new state on a spring (60, 14).
- Reduce Motion: the new state at once.
- "Next" works from the first frame.

The viewer panel is not part of the design. All words are ordinary dictionary words picked for the prototype, not from a textbook.
