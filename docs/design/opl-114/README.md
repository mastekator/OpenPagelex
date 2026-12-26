# OPL-114: texts in the Google voice and dialogues

A continuation of the OPL-111 prototype. The page opens on "New text", the start of the main path: kind and length, sending, the text, saving, the speaker button, consent, "Preparing the recording", the recording. The buttons beside the phone open every other state.

## Rules

- **New text.** Two choices on one screen: kind (two tiles side by side) and length (a list). The third length, the series of OPL-90, is one more row: `text-new-series`. The tiles go under each other when a word would not fit.
- **Dialogue.** A list of replies. Each person keeps one side, one tint (`talk1`, `talk2`) and one shape of the drop; the name is always written. The person who speaks first is the blue drop, whoever it is. Sides follow the direction of the app language, letters follow the language of the text.
- **Translation of a dialogue** opens inside each reply, under the original, so the name is written once. The reply under the eyes does not move when it opens.
- **The card above the buttons** has two uses: "Preparing the recording" and the reason of a failure. If the bar at the bottom would be taller than 45% of the screen, the card moves into the page, under the title (`DOCK_MAX`).
- **Changing state** (waiting, playing, stopped) keeps the scroll, the open translation and the open word.
- **Consent** has one text for a story, a dialogue and the settings. Its buttons come after the text.

New tokens: `talk1` #FFFFFF / #304099, `talk2` #FFE8F1 / #4B2F6E (light / dark). Highlighted words inside a reply in the dark theme lie on `bg-work`.

## Only in the prototype

The recording always takes 7 seconds; the real time is not measured yet. Both voices are the voice of the browser with a different pitch, not the Google voices.

## Files

- `screens.js`: screens and copy as `T(english, russian)` pairs. The block "Texts", `voice` and "Voice settings: Read texts" are new.
- `app.css`: the block "OPL-114" at the end. `tokens.css`: values.
- `sound.js`: `read` reads a text reply by reply. `flow.js`, `ink.js`, `sounds/`: earlier tasks.
- `fonts/`: SIL Open Font License (`OFL.txt`).

The viewer panel at the top is not part of the design. All texts are invented examples.
