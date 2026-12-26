# OPL-92: download the audio of a whole lesson

A continuation of the OPL-83 prototype. The page opens a lesson where 7 of 120 words have a recording. Press "Download audio": the download
runs live, you can leave the lesson and come back. The panel beside the phone opens every state by name. "New ones" in the viewer panel shows them together.

## Download the audio of a lesson

One card (`AppCard`) between the two buttons and the Words / Texts switch. It changes in place; nothing opens a window by itself.

| State | Screen | The card |
|---|---|---|
| Some words have no recording | `dl` | "Download audio", "To study offline. 7 of 120 ready". The whole card is a button |
| Another lesson is downloading | `dl-other` | says which one and how far, a tap opens that lesson |
| In progress | `dl-run` | the amber blot, bar, "42 of 120", Cancel |
| The minute after the limit per minute | `dl-wait` | the same card, the same height, a countdown |
| Stopped | `dl-stop-*` | the reason as a title, "42 of 120", what to do, Continue. Key and model: Open voice settings first, Continue under it |
| Some words failed | `dl-part` | names up to three words, then "and 4 more"; Download the rest |
| Everything is recorded | `dl-done`, then `dl-gone` | the amber blot is glad once; closed or after a restart there is no card |

Rules:

1. The number is always words with a recording out of all words of the lesson, so it never jumps between states.
2. `dl-ask` comes before every download, also before Continue and Download the rest. Only the number, the size and the last line of "What is not sent"
   change. One word: the word itself instead of the number. The buttons come after the text and scroll with it.
3. Size: 50 KB a word. Under 1 MB in KB, from 1 MB rounded to whole megabytes.
4. The bar: a solid part is what is saved, the pale part is the batch that is being asked for now (up to 15 words, or one word). It breathes while a
   request is on its way and stands still during the minute of waiting, when the blot and the countdown stay alive. A batch may take two minutes: this is the sign that nothing hangs.
5. Cancel asks nothing and shows `dl` at once. An answer already on its way is saved, the number grows by itself.
6. Gemini turned off or its key deleted: no card at all. An empty lesson: no card.
7. The last line (words in batches, how many batches worked, words one at a time) is shown in the result and after a stop, only for the last download,
   until the app restarts. Nothing arrived: no line. No batch was tried: only the words one at a time.
8. VoiceOver and TalkBack: the card is one group. Announced politely: the start, the minute of waiting, the reason of a stop, the result. The number and
   the countdown are never announced by themselves, they are read when the card gets focus. The start and the wait are announced without the countdown:
   "Waiting for Google, about a minute".

## Record again

In the word panel, right under the word, only for a word with a recording while Gemini is on and the spelling is not edited (`re`).
It acts at once and does not wait for Done; Cancel in the panel does not undo it. Waiting: `re-wait`, the speaker plays the old recording. Ready: `re-ok`, the
new one plays at once if the panel is still open. Failed: `re-net` and others, the old recording stays.

## Sounds (OPL-83)

Two sounds to choose from, with the same eight files each: `sounds/drops` (Drops: a drop falls into water, the default) and `sounds/notes`
(Notes: a soft mallet on wooden bars). The choice is in Settings, under the Sounds switch, and is hidden while the switch is off.
A tap on Drops or Notes plays `correct` at once, a tap on the chosen one too. The choice is kept when sounds are turned off and on.

How a drop is built: a click of the surface, 14 ms later one pure tone of the air bubble (about 1 to 1.2 kHz, climbs less than an octave, gone in
a tenth of a second), then a small droplet and a hollow space around. Pitches are not from a scale, or it becomes a melody.
A mistake is a big bubble deep under water, more than an octave lower and without the click.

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
Files are WAV, 44.1 kHz, 16 bit, mono, 0.2 to 1.5 s, without silence at the start.

### Origin and licence

Every file was computed by `sounds/make.py` from sine waves and noise for this project. There are no samples, recordings or third-party
sounds in it. The script and the files are under the licence of the repository, AGPL-3.0. Run `python3 sounds/make.py` to make them again.

The words in the prototype are read by the voice of the browser or the phone, nothing of it is stored here.

## The rest of the prototype

Clickable HTML prototype, iPhone size (393 x 852; narrower windows shrink the phone, down to 320).
`index.html` opens a lesson, in Russian. Style: "Ink blots".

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
