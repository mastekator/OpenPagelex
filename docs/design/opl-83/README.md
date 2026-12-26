# OPL-83: sounds of answers and of the end of a session

A continuation of the OPL-79 prototype: all earlier screens plus sounds. The page opens a question. Choose a sound in the panel
beside the phone and answer the cards, or play a scene. "New ones" in the viewer panel shows the screens this task touches.

## Sounds

Two sounds to choose from, with the same eight files each: `sounds/drops` (Drops: a thick drop of ink, the default) and `sounds/notes`
(Notes: a soft mallet on wooden bars). The choice is in Settings, under the Sounds switch, and is hidden while the switch is off.
A tap on Drops or Notes plays `correct` at once, a tap on the chosen one too. The choice is kept when sounds are turned off and on.

`sounds/drops-thicker` is the same drop, about 1.5 times lower and slower. It is only in the panel, to compare: the app gets one of the two as Drops.

How a drop is built: a dull smack and a heavy bubble (about 400 to 480 Hz) that opens slowly, climbs, then closes at once; 105 ms later the thread
behind it snaps. Two overtones carry the weight on a phone speaker, which cannot play the low tone itself. The ink is thicker than water, so there
is no click, no ring above 1.2 kHz and no echo. Pitches are not from a scale, or it becomes a melody.
A mistake is a lower lump that sinks: the only one that goes down.

| File | Scene | Starts at, ms | Inside the file |
|---|---|---|---|
| `correct-1..3` | Correct | 20, with the hop | three close versions in turn, so a hundred answers do not sound the same |
| `typo` | Correct, with a typo | 20 | the second, small drop at 280 ms of the scene: the drop that jumps out |
| `mistake` | Incorrect | 20 | the second, small tone at 420: the puddle gathers again |
| `skip` | I don't know | 20, with the nod | the quietest one |
| `drops` | Back on Today, cards are left | 460 | four drops 130 ms apart, each lands on the ground. A fifth drop is silent |
| `drops`, then `finish` | All done for today | 390, then 800 | the ground is nearer; `finish` starts with the jump |
| `finish` | Exercise without mistakes | 20, with the hop | |
| `drops` | Exercise with mistakes | 0, when the result opens | there is no blot on this screen |

Time is counted from the first frame of the scene. With Reduce Motion: answers the same, `drops` at 0, and only `finish` at 0 when all is done.
In the browser the sounds were within 25 ms of the drops and jumps drawn by `ink.js`.

Rules (`sound.js`):

1. The word is more important. While a word is read, an answer makes no sound; the sound is not played later either.
   A word that starts after the answer fades the sound out in 80 ms and starts at once.
2. One sound at a time: a new one fades the previous one out in 40 ms. The next screen cancels what has not started, and lets the rest ring.
3. No sound without its scene: a postponed Listen card, a skipped dictation word, a return to Today where nothing got smaller, the app start,
   the next question, touching the blot.
4. The meaning never depends on the sound: the icon, the words and the colour stay.
5. The Sounds switch in Settings is on by default and does not affect words. Turning it on plays `correct` once.
6. The app: silent mode mutes these sounds, music of other apps goes on as loud as before. This page does the opposite on an iPhone
   (it is heard in silent mode), otherwise it would seem broken.

Loudness is measured by `phone_loudness` in `sounds/make.py`: the loudest 200 ms, without what a phone speaker cannot play. The Indonesian
system voice reads a word at -15 to -18 dB; correct is -23, typo and mistake -25, I don't know -29, drops -24, finish -20.
Files are WAV, 44.1 kHz, 16 bit, mono, 0.1 to 1.6 s, without silence at the start.

### Origin and licence

Every file was computed by `sounds/make.py` from sine waves and noise for this project. There are no samples, recordings or third-party
sounds in it. The script and the files are under the licence of the repository, AGPL-3.0. Run `python3 sounds/make.py` to make them again.

The words in the prototype are read by the voice of the browser or the phone, nothing of it is stored here.

## The rest of the prototype

Clickable HTML prototype, iPhone size (393 x 852; narrower windows shrink the phone, down to 320).
`index.html` opens a question of the review, in Russian. Style: "Ink blots".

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
- `sound.js`: plays the sounds. When each one starts is in `PLAN`.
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
