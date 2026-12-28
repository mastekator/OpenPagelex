# Accessibility

OpenPagelex should work for people who use a screen reader, large text or less motion. It is not
there yet everywhere. This page says what is done, how it was checked and what is missing.

## What works

- **Screen readers.** Buttons and icons have labels. Words are marked with their language, so that
  the screen reader can use the right voice. Rows that are deleted with a swipe and the corners of
  the crop frame also have screen reader actions.
- **Large text.** Text follows the size set on the phone. A few parts stop growing earlier, see
  below.
- **Less motion.** Animations become simple and the blots stop reacting to tilt when motion is
  reduced on the phone, or with the app's own switch: Settings → Reduce motion.
- **Less transparency.** On iPhone, see-through panels become solid when Reduce Transparency is on.
- **Contrast.** In the light and dark themes, active text has a contrast of at least 4.5:1 with its
  background.

## How it was checked

| What | How |
|---|---|
| VoiceOver | Automated tests, and the accessibility tree in the iPhone simulator. **Not checked with VoiceOver itself on a real iPhone.** |
| TalkBack | Turned on in the Android emulator for three screens: a lesson, a review question and the result of Spelling. Other screens were not checked with it |
| Large text | Automated tests at up to about 3 times the normal size, many of them on a screen 320 points wide |
| Contrast | Calculated from the theme colors for text and its background. Icons and borders are not covered, and there is no automated test for it |
| Reduce motion | Automated tests |

## Known problems

- With the largest text, some words break in the middle: the word you learn in the answer panel of
  a review, and words and numbers on the Download audio card.
- Some parts grow less than the rest: menu labels up to 1.2 times, the top bar and the counter in a
  review up to 1.5, icons, language codes and the picker of new cards per day up to 1.6, screen
  titles and labels of large buttons up to 1.7.
- Two kinds of inactive text have a contrast below 4.5:1: an inactive text button in the top bar of
  a screen (3.9:1 in the light theme) and of a panel (4.3:1 in the light theme, 4.1:1 in the dark
  one).
- On some screens a screen reader says "Back" twice for the back button.
- The app does not react to Increase Contrast.
- The app works only in portrait orientation.
- Listen cards in a review need hearing, and there is no switch to turn them off.

## Tell us about a problem

[Open an issue](https://github.com/mastekator/OpenPagelex/issues/new/choose) and choose Bug. Say
which screen it is, which phone you have, and which accessibility settings are on. Please do not
attach textbook pages.
