# OPL-79: choosing a model from the full list of the provider

A continuation of the OPL-33 prototype: all earlier screens plus the new ones. "New ones" in the viewer panel shows only what OPL-79 added or changed.

Clickable HTML prototype, iPhone size (393 x 852; narrower windows shrink the phone, down to 320).
`index.html` opens the AI settings, the start of the OPL-79 flow, in Russian. Style: "Ink blots".

The viewer panel at the top is not part of the design. It switches one screen / all screens, theme
(System, Light, Dark), language (RU, EN), tilt (the mouse on a computer, the motion sensor on a phone after a
permission), text size (regular, large = 1.5, largest = 3.1), width (393 or 320), the phone (iPhone, Android with the gesture bar, Android with three buttons)
and the step of the day for the Today blot. "Motion" opens the motion lab: every animation on a button, slow motion, Reduce Motion, frame cost.
The choice is kept in the address. The on-screen keyboard is a stand-in for the system one.

- `tokens.css`: every visual value. The Flutter theme file uses the same names.
- `app.css`: components, built from tokens (apart from the device frame, the fake page and the fake keyboard).
- `screens.js`: screens and all interface copy as `T(english, russian)` pairs. `judge` and `slip` are a
  reference for checking a typed word (design document 4.2) with their own self-check.
- `ink.js`: the liquid characters and the big button: spring contour, drops, poses, one clock. A reference for the
  Flutter painter. Spring constants are at the top. What plays on which screen is in `screens.js`, section "motion".
- `fonts/`: SIL Open Font License (`OFL.txt`).

Rules that carry the design:

1. Two kinds of screens. Play (Today, review, exercises, empty states): blots, hand-cut cards, Shantell Sans for titles, numbers and buttons.
   Words, translations and answers are always in the system font: handwritten Cyrillic letters look like Latin ones.
   Work (`work: 1`: checking words, photos, sending to AI, texts, settings, key, backup): pale page, flat groups,
   system font for content, no characters.
2. Orange is the main action. Blue is links, selection and the hero blot. Correct and mistake always come with an icon and words.
3. The Today blot is one function of one number, cards left / cards at the start of the day: `Ink.day(left)` for shape and face, `blotScale(left)` for size.
   The app keeps the lowest value of the day, so the blot never grows back.
4. Content scrolls under the clock and under the tab bar. Bars are a translucent blur with a soft edge, solid when
   Reduce Transparency is on.
5. Tilting the phone moves only the ink, by a few points: `TILT` in `ink.js` holds every number (limits, smoothing, zero).
   Zero is how the phone is held now, not a phone on a table. Question and answer screens get 40%. Texts and buttons never
   move. Off with Reduce Motion, off screen and in the background.

All words, pages and names are invented. System menu names were read from iOS 27 and Android 17.

Model screens come from `model()` in `screens.js`, group "Model". The rules:

- "Recommended" is the list built into the app, the first one is the default. "All models" is what the provider sent, without the recommended ones.
- A chosen model that is not recommended is always the first row of "All models": while loading, without internet and after it has left the list.
- Order: letters from A to Z, numbers from large to small (`byModel`). More than 20 models: a search field.
- "Default" and "Removed" are values of the row, not subtitles.
- A choice made in the prototype is kept until the tab is closed. Model names are samples.

Voice states come from `VO` in `screens.js`: `wait` or the reason of a failure. Texts that differ between iPhone and Android go through `DEV(ios, android)`;
everything else is shared.

`styles.html` (with `styles.css` and `styles.js`) is the earlier comparison of three style directions; number 2 was chosen.
