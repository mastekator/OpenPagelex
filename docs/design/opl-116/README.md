# OPL-116: words in sentences and a series of texts

A continuation of the OPL-114 prototype. The page opens on a lesson that has just been saved, the start of the main path: the offer, "New text", sending, the series, saving, then the review with sentences. The buttons beside the phone open every other state.

## Rules

- **Ink covers what is not known yet.** The missing word is a blot on a line; its width never depends on the word. The translation of the sentence lies under ink, so its place is there before the answer and the options do not move after it.
- **Large text** (above 1.3, `TRPANEL`): no ink, the translation of the sentence is in the answer panel. **Typing**: no ink either, the keyboard needs the place.
- **The longest sentence** is 90 characters, `SENMAX`. A wide letter (Chinese, Japanese, Korean) counts as two.
- **When the question does not fit** (`fitSen`): first the blot behind the button leaves, then the options get lower (104 to 92). The same before and after the answer.
- **The highlighted word** has a background, an underline and a heavier weight. A screen reader hears "highlighted: ..." and "missing word".
- **After a mistake** the panel starts with the word; "will come back" is the last line, like in typing.
- **A series** is one more length in "New text". One result with all parts; saved parts are rows of one card and keep their numbers when another part is deleted.
- **Rewrite**: Cancel leads back to the series that is not saved.

New tokens: `smear` #CFE0FF / #4E62C8 (light / dark), the ink over a translation; `sentence`, 500 1.2 of the text size, line height 1.45.

## Files

- `screens.js`: the block "Words in sentences and a series of texts (OPL-90)": screens, copy as `T(english, russian)` pairs, sentences and edge data. `senAsk` draws the question.
- `app.css`: the block "OPL-116" at the end. `tokens.css`: values.
- `flow.js`, `ink.js`, `sound.js`, `sounds/`: earlier tasks. `fonts/`: SIL Open Font License (`OFL.txt`).

The viewer panel at the top is not part of the design. All texts are invented examples.
