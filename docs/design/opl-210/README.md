# OPL-210: a hint when the chosen model is not a recommended one

A continuation of the OPL-206 prototype. The page opens on "New text" with a model outside the recommended ones: change the kind and the length, press "Choose a model", pick the recommended one, go on to the ready text. The panel beside the phone jumps to a state. "New ones" in the bar at the top shows all 24 screens of this task in four parts.

## Files

- `hint.js`: everything new. The two hints, the path, states, edge data, the panel.
- `app.css`: the block "OPL-210" at the end. One new token, `--hint`: light #DFE9FF, dark #25327F.
- `run.js`: the kind and the length lead to the next screen of this path.

## Where it stands

| Place | When | What |
|---|---|---|
| "New text", instead of the first line | the chosen model is not in the recommended list of its provider | the hint and "Choose a model" |
| A text that is not saved, under "N of M words used", before the hint about the voice | the text came from such a model | the hint and "Choose a model" |
| The same place, after another model was chosen | the chosen model is not the one that wrote the text | "... is chosen now. Press Rewrite ...", no button |
| A saved text, photos, the voice model | never | |

The hint never blocks "Next". The name after "We recommend" is the first recommended model of the chosen provider.

## Sizes

Plate `hint`, corners 16, padding 12, no padding at the bottom under the button. Icon `pen` in `link`; above the text when the text is over 1.6 or the plate is narrow. Text `sub` in `ink`, model names 600, always left to right. The button is a line of `headline` in `link` with an arrow, at least 44 high, at the start of the text. A model name up to 24 characters does not break in regular text; otherwise it breaks after a hyphen first.

All texts are written for the prototype, not taken from a textbook.

---

# Earlier: OPL-206: ink over a translation, and a word to press

A continuation of the OPL-204 prototype. The page opens on a question with a sentence: press the highlighted word, then the ink over the translation, then an answer. The panel beside the phone jumps to a state and can show the touch areas. "New ones" in the bar at the top shows all 62 screens of this task in five parts.

## Files

- `cover.js`: everything new. `Spill` is the ink, `Key` is the word, then states, edge data, the panel.
- `screens.js`: `sentence` makes a key of the word, `senAsk` marks the place of the translation.
- `sound.js`: `speak` tells when the word has been read.
- `app.css`: the block "OPL-206" at the end. `tokens.css`: `spill`, `spill-lo`, `key`, `key-down` are new, `smear` is gone.

## The ink

One puddle for all lines, built from the boxes of the laid out lines. The text under it is not drawn before the answer.

| Element | Value |
|---|---|
| Base | the box of all lines, 3 wider at both sides, at least 84 wide, never closer than 5 to the end of the text room; corners 0.86 of half the smaller side |
| Swells | a fixed row of 12 lengths and heights, about 46 along the edge each; out by up to 9 at the sides and below, 5 above |
| Outline | a point every 7 along the edge, joined with quadratic curves through the middles, like the other ink |
| Colours | body `spill`, the same shape 3 lower `spill-lo`, gloss `shine` 3 thick at the start of the text |
| Drops | two at the end, r 3.4 and 2; one r 2.4 above the corner if there is no room; none with one line |
| Right to left | the whole picture is turned over |

Leaving, 560 ms, after any answer: the start of the puddle runs to the end of the lines in fingers and opens the text in the order of reading (ease in and out, over the first 82% of the time), it keeps its height until 75% of the way, then a drop of 22 shrinks to nothing. Nothing waits for it.

A tap before the answer: 420 ms, one and a half swings that fade out, the swells grow and shrink by up to 0.9, the height by up to 0.24, sideways by 3. A tap during it is ignored. It starts on a finished tap, so scrolling from the ink does not shake it. Reduce Motion: no shake, and the ink is gone at once.

## The word

| State | Look |
|---|---|
| At rest | a key: fill `mark`, line 1.5 `key`, lower edge 3 `key`, corners 8 / 7 / 9 / 7; 4 over the letters at the sides, 2 more to the next word |
| Finger, waiting, being read | the key is down: 3 lower, no lower edge, fill `key-down` |
| Read, or failed | up again; the reason of a failure stands at the speaker, as now |
| Nothing can read it | the flat mark with a line under the letters, as now |

Up and down take 80 ms, at once with Reduce Motion. A second tap: up for 90 ms, down again, the word starts over. The ring of waiting is only on the speaker. When the word sounds by itself or by the speaker, the key does not move.

Touch area: every line of every highlighted place, at least 44 x 44 (48 x 48 on Android), centred on it; the nearest one wins. It does not move with the key. The line height is not changed.

All sentences are written for the prototype, not taken from a textbook.

---

# Earlier: OPL-204: the line of a dialogue that sounds, and the way back to it

A continuation of the OPL-180 prototype. The page opens on a saved dialogue that has a recording: press the speaker and listen, then scroll away. The panel beside the phone jumps to a state. "New ones" in the bar at the top shows all 22 screens of this task in five parts.

The idea: the small drop before the name wakes up and talks. It is the same drop that jumps on the card "Preparing the recording".

## Files

- `follow.js`: everything new. The follow rules (`Follow`), the button, states, edge data, the panel.
- `screens.js`: `inkDrop` got a face, `dialogue` takes its lines from the caller.
- `run.js`: opening a translation keeps the sounding line in its place.
- `app.css`: the block "OPL-204" at the end. One new token, `--talk-now`.

## The sounding line

| Element | Value |
|---|---|
| Outline | 3, drawn inside the bubble, `talk-now`: light #1E4AC9, dark #F3F6FF. Replaces `edge` |
| Drop | 9 larger than at rest, grows by 9 to the start and 6 up, over the outline; the name and the text do not move |
| Face, in the box of 24 | eyes r 2.1 `shine`, 5.8 apart, pupils r 1.05 `face`, mouth 4.6 x 3.4 `face` |
| Motion | outline 0.2 s, drop 0.3 s; it jumps like on the card (1.2 s, 5 high), the mouth opens and closes every 0.44 s |
| Reduce Motion | outline, large drop and face at once, nothing moves |

## Where the page stops

The free height is from the top bar to the bottom buttons with their card. The button is not counted.

1. The line is whole there: the page does not move.
2. Otherwise its top comes to 20% of the free height, so the line before it is seen.
3. The next line does not fit under it: the line goes up until it does, at most to 12 under the bar.
4. The line is higher than the free height: its start stands 12 under the bar.

The page moves for 0.5 s, slow at both ends. A new line during the movement gives it a new goal.

## Who leads

- Seen means at least 24 points of the line in the free height. The old or the new line is seen, or the page is on its way: it follows. Neither is seen: it stays, and the button is there.
- A finger on the screen or a page that still rolls: nothing moves by itself. A line that began meanwhile is brought when the page stands still, if it is seen at all.

## The button

44 high, 8 over the bottom bar, in the middle, `link` / `on-link`, corners 22 / 26 / 21 / 24, arrow 24 up or down to the line. Text `headline`, grows up to 22 pt (20 pt at a width of 320), so it always stays in one line. It comes from 12 below in 0.25 s and fades in 0.2 s. The soft edge of the bottom bar goes up 28 over the button, so no text is cut by it. The page gets as much room at its end.

All lines are written for the prototype, not taken from a textbook.

---

# Earlier: OPL-180: pages of a lesson from a PDF

A continuation of the OPL-165 prototype. The page opens on an empty "Today"; press "Add pages", then "Choose from a PDF". In the file window every file leads to its own case. The panel beside the phone jumps to a state. "New ones" in the bar at the top shows all screens of this task in six parts.

The idea: four slots above the button. At most four pictures go to the AI at a time, and the slots show them: what the draft has already, which pages are marked, what is free. A number in a slot scrolls to its page.

## Files

- `pdf.js`: everything new. Made-up files and pages, the panel, opening, the grid, slots, the row with the number, failures, edge data.
- `app.css`: the block "OPL-180" at the end. No new tokens.
- `run.js`, `levels.js`: one line each, the gallery and the panel beside the phone.

## Sizes

| Element | Value |
|---|---|
| Grid | two columns at any width and text size, gap 20, box 3:4, a page is fitted inside and keeps its own shape |
| Marked page | frame 4 `link` with a gap of 2, tick 32 (`link` / `on-link`), the number becomes a pill |
| Empty mark | 32, `shine` with a ring 2.5 `blot`; at the limit empty marks disappear |
| Slot | 44 x 52, gap 2, corners 11 / 9 / 12 / 8 and mirrored for every second one |
| Row with the number | field 48 high, border 2 `link`; the page comes to the top and gets a frame 7 `lip` for 0.5 s, gone by 1.5 s |

At 320 pt or with text over 1.2 the words stand above the slots, the slots are 66 x 44.

All file names, pages and texts are made up for the prototype, nothing is taken from a textbook.

---

# Earlier: OPL-165: study without a textbook

A continuation of the OPL-129 prototype. The page opens on an empty "Today"; press "Make a lesson with AI" and walk to the end. The panel beside the phone jumps to a state. "New ones" in the bar at the top shows all 82 new screens in seven parts.

The idea: a correspondence with the pink blot. It asks, as it does in review; what the person says is a blue bubble at the right, and any bubble can be pressed and changed.

## Files

- `nobook.js`: everything new. Questions (`ASK`, `TEST`), the chat, the sheet that changes one answer, sending, checking the words, the next lesson, edge data, the panel.
- `levels.js`: the mark "Made by AI", the offer on "All done for today". `screens.js`: the lesson shows both.
- `app.css`: the block "OPL-165" at the end. No new tokens.

## Sizes

| Element | Value |
|---|---|
| Ready answer | min height 50, min width 44%, max 94%, right aligned, border 2 (bottom 5), corners 26 / 22 / 9 / 28 and the mirrored set for every second one, gap 8 |
| Given answer | min height 44, max width 88%, `link` / `on-link`, pencil 1.1em |
| Field | 50 high, grows to four lines, then scrolls. 200 characters, the counter appears at 40 left |
| "I know it" | 34 high inside a 44 touch area, outline `line`; pressed: `link` fill and a check mark |
| Dark theme | ready answers are filled with `bg`, the question bubble with `link-soft` |

## Rules

- The chat opens at its question: earlier answers go up under the bar when there is no room for everything (`chatAt`).
- Text over 1.2: the field stands after the answers instead of over them; the offer of a harder lesson stands after the list.
- Half or more words are known: `known * 2 >= all words that came`.
- The pressed answer flies to its place above, 460 ms, the common curve; the next question appears as in review. Reduce Motion: at once.

All questions, words and topics are written for the prototype, not taken from a textbook.

---

# Earlier: OPL-129, a sentence stays in sight after the answer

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
