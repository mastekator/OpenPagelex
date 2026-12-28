# OPL-169: vibration of the blot and the words, the sound of the big blot

A continuation of the OPL-142 prototype. The page opens with the app start. The panel beside the phone (below it on a phone) plays every scene. A browser on an iPhone cannot vibrate, so the picture of the phone shakes at the moment of every touch; an Android browser gives the signal of a weak motor.

## Files

- `feel.js`: everything new. `FEEL` is the whole table of the vibration, `FEEL_STILL` the same with Reduce Motion, `FEEL_WEAK` for a motor that can only be switched on and off. To change a strength or a moment, change a number there.
- `sound.js`: `PLAN`, when each file starts. New: `launch`, `more`.
- `sounds/make.py`: `gather` in both sets. The other files are the same as in the app, byte for byte.
- `screens.js`: "Settings", the card "Vibration".

## The sound `gather`

Drops join the blot from 340 to 620 ms at the app start (seven of them) and from 320 to 620 ms after "more new cards" (five), so one file fits both. It starts at 335; its last tone, 285 ms later, falls on the last drop. Length: 565 ms (`drops`), 595 ms (`notes`), so it ends together with the scene. Loudness -27 on the scale of `make.py`: a correct answer is -23.

- `drops`: four small lumps of ink, each bigger, lower and louder than the one before, then a round one that closes the shape. `drops.wav` at the end of a session does the opposite: separate drops go away and climb.
- `notes`: four soft tones from above and below close in on the home tone.

With large text the button is farther from the blot, so the last drop comes later: at 690 with 1.5, at 735 with 3.1 on 320. Count from the first drop that joins, not from the press: the way from the first to the last is 0.28 to 0.3 s everywhere.

Origin: computed by `make.py` from sine waves and noise. No recordings, no third-party sounds. AGPL-3.0, like the repository.

## Checked

Every scene: the touches come within 5 ms of the table. "Settings": Russian and English, light and dark, 393 and 320, text 1, 1.5 and 3.1. Strength cannot be judged here, only on a phone.

---

# Earlier: OPL-142: more new cards on "All done for today"

A continuation of the OPL-140 prototype, so the line about words that grew is on the same screen. The page opens with the finished day: press "20 more new cards", answer two cards, and the day is done again. The panel beside the phone jumps to a state. "New ones" in the bar at the top shows all of them.

The idea: the day is done and stays done. The button is white and quiet, it offers and does not push. When it is pressed, ink runs from the button back into the blot.

## Files

- `more.js`: texts, states, the panel beside the phone.
- `ink.js`: `fill`, the growth of the blot, the opposite of `drain`.
- `run.js`: the branch `!was && to` in `open_` starts it.
- `app.css`: `.pool.fin`, `.pool.big`, `.grew`, `.morec`. No new tokens and no new components.

## "All done for today", from top to bottom

| Part | Style | Space above |
|---|---|---|
| Blot at the size of a finished day | as in the app, but the area has no minimum height, 28 above the blot | |
| "All done for today" | title, centred | 20 |
| "24 cards reviewed. Tomorrow: 41." | sub, ink2 | 8 |
| "6 words grew today" (OPL-140), no line when 0 | headline | 12 |
| Button "20 more new cards", secondary, full width | button | 20 |
| "You'll review them in the coming days." | sub, ink2, centred | 8 |
| "Practice before class" and the lessons | as in the app | as in the app + 8 |

- Without the button, its place is taken by one line in the style of the line under the button. No box and no icon: a box would look like something to press.
- The pink blot ends at the lower edge of the big one, so it never lies on the headline (it did at 320 and with large text). The same rule for a number that stands under the blot with large text.
- When marks and "words grew" do not fit in one line, the marks go above the text.

## Which state

Count the new cards that can be shown now, then:

1. None: "No new cards for now...". Wins over the limit of 0.
2. The limit is 0: "New cards are off...".
3. Otherwise the button. Number = min(limit, count). When count <= limit, the line starts with "These are your last new cards."

## Texts

| | Russian | English |
|---|---|---|
| Button, one | Ещё {n} новая карточка (1, 21) | {n} more new card |
| few | Ещё {n} новые карточки (2, 3, 4) | {n} more new cards |
| many | Ещё {n} новых карточек (5, 20, 100) | |
| Line under it | В следующие дни они вернутся на повторение. | You’ll review them in the coming days. |
| the set is 1 card | В следующие дни она вернётся на повторение. | You’ll review it in the coming days. |
| Before it, when nothing is left after this set | Это последние новые карточки. | These are your last new cards. |
| the set is 1 card | Это последняя новая карточка. | This is your last new card. |
| No new cards | Новых карточек пока нет. Добавьте параграф, чтобы учить дальше. | No new cards for now. Add a lesson to keep learning. |
| The limit is 0 | Новые карточки выключены: в настройках стоит 0 в день. | New cards are off: the limit in Settings is 0 a day. |

The singular line depends on 1 exactly, not on the plural form "one" (21 cards are "they"). Non-breaking spaces: around the dash in "Завтра — 41", between a number and its word, after "в".

No space on the phone: the alert the app already has, over the same screen.

## After pressing

1. The usual Today opens at once, "Review" works from the first frame. Review does not start by itself. A second quick press does nothing: the button is gone.
2. The happy blot stays as it was, its own small drops come home.
3. Five drops leave the place of the pressed button: radius 12 and 10 (box 120), 17 apart, one every 80 ms from 60 ms (the order is in `fill`), each flies 420 ms.
4. Every drop that joins adds a fifth of the missing area: `size = sqrt(lerp(from², 1, got / 5))`, spring `size`. The first one makes the face calm.
5. With the last one, about 0.7 s after pressing, the number appears: 260 ms, opacity and scale from 0.8. A small hop of 90.
6. The lessons slide to their new place in 420 ms, "of them are new" fades in after 250 ms.
7. No sound (changed in OPL-169: `gather`).

Later the blot shrinks by the share of this set: 10 of 20 left is half of the way, the same as in OPL-135. The growth fits every case where a finished day gets cards again; without a pressed button the drops come from 100 below the centre.

Reduce Motion: no drops and no slide, the calm blot of full size fades in over 200 ms (`poseFade`), the number is there at once.

## VoiceOver and TalkBack

- Button: "20 more new cards, button". The line under it is read next.
- After pressing the focus goes to the number: "20 cards". Nothing waits for the animation.
- Blots and marks are not read.

The viewer panel is not part of the design. All words are ordinary dictionary words picked for the prototype, not from a textbook.
