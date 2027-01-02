# Changelog

## 0.1.1 (2027-01-02)

- In a review, at least 5 other cards come between two cards of the same word, also after a mistake.
  When there are not enough other words, the word shown longest ago comes next.
- “Continue” reads a text on from the line where a word, “Stop”, a call or another app stopped it. The
  button is on the page and in the panel of a word. A story in the Google voice goes on from about
  3 seconds earlier; a story in the phone's voice starts from the beginning.
- A word you tap in a text sounds at once. If VoiceOver or TalkBack is on, it sounds only after a tap
  on its speaker.
- With the Google voice, a word you tap in a text brings other words of the lesson that have no
  recording yet, up to 15 in one request, so the limit lasts longer. The app asks you first. Other
  words still go one at a time.
- The Google Gemini voice now uses `gemini-3.8-flash-lite-tts` by default. If you chose a voice model
  yourself, it stays. Finished recordings stay too and are not downloaded again.
- The signed APK for Android is now built on GitHub and added to every release.

## 0.1.0 (2026-12-31)

The first version, for iPhone and Android. On Android you install a file, on iPhone you build the app
yourself.

### Lessons

- Add a lesson from up to 4 photos of a textbook page: AI finds the words, you check and correct
  them. Or enter the words by hand.
- Or choose the pages in a PDF: scroll to them or go to a page by its number. The phone reads the
  file itself, only the chosen pages go to the AI.
- One language to learn, and one or more languages to translate into.
- An unfinished lesson stays in a draft.
- Every word has a level, from New to Learned, and every lesson shows how many of its words are on
  each level.

### Review and exercises

- Spaced repetition in three directions: see a word, recall it, hear it. First with answer options,
  later by typing.
- When everything for today is done, take one more set of new cards, only for today.
- An answer shows the new level of the word, and a finished day shows how many words have grown.
- Small typos are accepted and shown.
- Questions can use a sentence from a saved text of the lesson.
- Spelling and Dictation exercises that do not change review dates. They go in batches of about 10
  words and show which words are correct, not asked yet or left to fix.
- Words to fix: the mistakes of the review and exercises of a lesson in one list, with questions
  about them in batches of about 10 words. A word leaves the list after a right answer on another
  day. The answer says so, and the screen of the word tells where the mistakes were.

### Texts

- AI writes a short text, or a series of texts, from the words of a lesson, with a translation of
  each sentence.
- A series is one item in the list, and every part leads to the next one.
- Or a dialogue between a woman and a man, with a translation inside every line.
- Texts from the recommended Google models are made in the background: a lost connection or a hidden
  app does not lose them.
- Tap a word in a text to see its translation.
- When the chosen model is not a recommended one, the app says that a text may make less sense and
  leads to the choice of a model.

### Voice

- Words are read by the system voice, or by the Google Gemini voice if you add a key for it.
- Download the audio of a whole lesson to study offline.
- Whole texts are read by the system voice, or by the Google Gemini voice after one more consent.
  Its recording is saved and then plays offline. In a dialogue she and he have their own voices, the
  line that sounds is marked and the page follows it.

### AI

- Your own key for Google Gemini, Anthropic or OpenAI. The app has no server of its own.
- Choose a model from the provider's list.

### Data

- Everything is stored on the phone. Save all of it to a file and restore it on iPhone or Android.

### Look and sound

- Ink blots that react to answers, touch and tilt, and a switch to reduce motion.
- Light and dark themes. The interface is in English and Russian.
- Sounds at launch, when you take more cards, after answers and at the end of a session.
- Vibration at launch, after answers, when a word grows, when the blot of the day changes, after an
  exercise without mistakes, at the end of a long wait and when you touch a blot, with a switch of
  its own.
