# Security

## Supported versions

Only the latest version gets fixes.

## Report a vulnerability

Use the private form: [Report a vulnerability](https://github.com/mastekator/OpenPagelex/security/advisories/new).
Please do not open a public issue for it.

Say what happens, how to repeat it, and which phone and version of the app you have. Do not send
your AI key or photos of textbook pages, not even in a private report. A made-up example is enough.

This is a small open source project, so there is no promised response time and no reward.

## What counts as a vulnerability here

- **The AI key leaks**: into a log, an error message, a backup, the database, or to any address
  other than its own provider.
- **A provider gets more than it should**: anything that is not in the lists below, or a request
  that the user did not agree to.
- **A backup file from someone else does harm**: it runs something, or it damages or replaces your
  data without your consent.
- Anything else that lets another app or person read or change the data in the app.

## What the app sends

OpenPagelex has no server of its own, no analytics and no crash reports. It sends requests only to
the providers you give a key for: Google, Anthropic or OpenAI for photos and texts, Google for the
voice. Their addresses are written in the code and all use HTTPS.

What a provider does with the data is up to its own terms. **On Google's free plan, Google may use
the photos, words and texts you send for its own products.** The app says so too.

**The AI for photos and texts**, when you press the button that sends:

| Request | What is in it |
|---|---|
| Find words in photos | Up to 4 photos of the lesson as you cropped them, the names of the language you learn and of the languages you translate into, an instruction |
| Write a text | Words of the lesson with their translations into one language, the names of the two languages, the length of the text, whether it is a story or a dialogue and how many parts it has, an instruction |

The screen before each request shows what will be sent.

**Texts from the recommended Google models are made in the background.** Google keeps the request and
the text until the app gets the text or you cancel, usually a few minutes. Then the app asks Google
to delete them. If that fails, for example because there is no connection or the phone has closed the
app, Google keeps them for as long as its plan says: one day on the free plan, 55 days by default on
a paid one. There are no photos and no key in them.

**The Google voice**, only if you have added a key for it and agreed:

| Request | What is in it |
|---|---|
| Play a word that has no recording yet, or record it again | The word, the name of its language, an instruction to read it aloud |
| Tap a word in a text, if it has no recording yet | If you have agreed to several words at once: that word and other words of the lesson that have no recording yet, up to 15 in one request. If you have refused, only that word. Until you answer, nothing goes if there are several such words. Also the name of their language and an instruction. The translations, the notes, the text you tapped in, the name of the lesson and your progress are not in it |
| Download the audio of a lesson | The words that have no recording yet, up to 15 in one request, the name of their language, an instruction. The app asks before it starts |
| Play a saved text that has no recording yet, if you have also agreed to that | The whole text, the name of its language, an instruction to read it aloud. In a dialogue also which lines are of the woman and which are of the man, but not the names over the lines. The translation, the title and the words of the lesson are not in it |

Once you have agreed, words go without asking each time: one at a time in review, in exercises and
in the word list, and up to 15 at once when you tap a word in a text. The screen where you turn the
voice on says so. If you turned it on in a version that did not say it, the app asks you before the
first such request, and sends none of these words until you answer. You can change the answer in the
voice settings. Texts need a consent of their own: after it, a text goes when you press the speaker
on it. Writing, saving or opening a text sends nothing to the voice, and a text that is not saved is
read only by the phone. The recording stays on the phone and is deleted together with the text, so a
text is not sent again while it has one. You can turn texts off in the voice settings. The app asks
Google not to store these requests.

These requests also carry your key and the name of the model. To check a key or to load the list of
models, the app sends the key and nothing else.

The system voice of the phone is used only if it works offline.

## What protects your data

- Keys are in the Keychain on iPhone and in storage protected by the Android Keystore on Android.
  On iPhone they stay on that device and are not synced.
- A key is used only for its own provider, and requests do not follow redirects.
- Errors inside the app carry only the kind of the failure and the HTTP code, not the provider's
  answer, because an answer can repeat the key.
- Photos are drawn again before they are sent, so the place and time of the shot are not in them.
- Backups have no drafts, keys, photos or voice recordings in them.
- Before a backup replaces your data, the app checks its size, version, structure and integrity. If
  the replacement fails, the old data comes back.
- On Android, the system backup and phone-to-phone transfer are turned off for the app.

## Known limits

- The database and the backup file are not encrypted by the app. Anyone who has the file can read
  your words.
- On iPhone, the database, the voice recordings and the photos of drafts can get into the iCloud or
  computer backup of the phone.
- On iPhone, a key can stay in the Keychain after you delete the app. Delete the key in the app's
  settings first.
- The key is visible on the screen while you enter it.
