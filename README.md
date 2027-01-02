<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/brand/banner-dark.png">
  <img src="assets/brand/banner-light.png" width="100%" alt="OpenPagelex. Learn a new language through the ones you already know. A smiling blue ink blot climbs out of an open book. Ink drops fall around it, each with the word “rain” in another language: Indonesian, German, Japanese, Spanish and French.">
</picture>

[![License: AGPL-3.0](https://img.shields.io/badge/license-AGPL--3.0-0969a8)](LICENSE)
[![CI](https://github.com/mastekator/OpenPagelex/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/mastekator/OpenPagelex/actions/workflows/ci.yml?query=branch%3Amain)

Take a photo of a page in your textbook. AI finds the words and translates them, you check the list,
and the app brings each word back when it’s time to review it. For iPhone and Android. It’s not in
the app stores: on Android you install a file, on iPhone you build the app yourself, step by step.

**[Try the demo in your browser](https://mastekator.github.io/OpenPagelex/)**: about 5 MB, no sign-up.

**One word, several translations at once.** Study any language and see its words in two, three or
more languages you know. For example, study Indonesian and get every word in both English and
German.

You bring your own AI key. Google has a free plan, and it comes with
[limits and terms](#where-your-data-goes) worth reading first. No AI? Type the words in: reviews and
exercises work without it.

## How it works

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/brand/step-1-dark.png">
    <img src="assets/brand/step-1-light.png" width="248" alt="1. Snap the page. Three photos of a lesson, ready to crop and send.">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/brand/step-2-dark.png">
    <img src="assets/brand/step-2-light.png" width="248" alt="2. Check the words. A list of words, each translated into English and German; one is marked “AI is not sure”.">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/brand/step-3-dark.png">
    <img src="assets/brand/step-3-light.png" width="248" alt="3. Review. A pink ink blot asks what “kehujanan” means; four answers to choose from.">
  </picture>
</p>

1. **Snap the page.** Up to four photos or PDF pages at a time. Crop them and see exactly what the
   AI will get. Nothing is sent until you say so.
2. **Check the words.** Fix a translation, remove what you don’t need. If the AI wasn’t sure about a
   word, it’s marked. Only the words you save go into review.
3. **Review.** See the word, recall it, catch it by ear. The app checks your answer and picks the day
   the word comes back.

## Install

OpenPagelex is not in the App Store or Google Play. On Android, download the APK from the
[latest release](https://github.com/mastekator/OpenPagelex/releases/latest) and open it on the phone.
On iPhone, you build the app on your own computer and install it over a cable.

| Phone | iPhone | Android |
|---|---|---|
| **Guide** | [Install on an iPhone](docs/install-ios.md) | [Install on an Android phone](docs/install-android.md) |
| **You need** | A Mac with Xcode and Flutter, a free Apple ID | Only the phone |
| **System** | iOS 15 or newer | Android 7.0 or newer |
| **Works for** | 7 days, then you install it again over the old one. Your words stay. | No time limit. Install a new version over the old one. Your words stay. |

**Then add an AI key, or skip it.** The app shows where to get a free Google Gemini key. A key from
Anthropic or OpenAI works too. The free plan has a limit; when it runs out, try again later or type
the words in.

**Save a backup before you reinstall.** If you delete the app, your words are deleted with it.
A backup has no drafts in it, so save them as lessons first.

## Why it’s different

- **Your textbook sets the plan.** You study the words of the lesson you are on, not a ready-made
  list.
- **Several translations at once.** One photo gives you every word in all the languages you chose.
- **No server and no account.** There is nothing to sign up for. Your words live on your phone, and
  you can take them out in one file.
- **Your own AI key, or no AI at all.** You choose the provider and the model, and you see what will
  be sent before a photo or a request for a text goes out.
- **No streaks and no guilt.** Miss a week, and the words simply wait for you.

## What’s inside

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/brand/inside-dark.png">
  <img src="assets/brand/inside-light.png" width="100%" alt="Two screens and a laughing amber ink blot. A short text with the words of the lesson highlighted and one of them translated into English and German. A spelling exercise: “jendla” is accepted as “jendela” with a typo.">
</picture>

- **Translations side by side.** AI fills in all your languages from one photo, and after each answer
  you see them together. The first language is the main one: texts are translated into it, and Recall
  and Spelling ask from it. The other questions of a review take turns with all your languages.
  If you add a language later, you type its translations for the words you already have.
- **Texts made of your words.** AI writes a short text, a dialogue or a series of texts with the
  words of the lesson. Tap a highlighted word to see what it means, or open the full translation.
  Saved texts work offline.
- **Typing, when you’re ready.** Recall a word right three times in a row, on different days, and
  from then on you type it yourself. A mistake brings the options back. A one-letter typo still
  counts as correct if the word has four letters or more.
- **Exercises before class.** Spelling and dictation for a whole lesson. They don’t change your
  review dates.
- **Words to fix.** Your mistakes from a lesson, collected in one list. A word leaves it once
  you get it right there on another day.
- **Every word has a level.** From New to Learned, so you can see how far a lesson has come.
- **Every word out loud.** Your phone’s own voice works offline, if it has one for your language. For
  a livelier one, turn on Google Gemini, which works with a free key too, and download the audio of a
  whole lesson.
- **A blot that cheers up.** It starts the day big and calm and gets smaller and happier as you
  review. No points, no streaks, no guilt.
- **Backup in one file.** Move your words and progress between iPhone and Android, or keep a spare
  copy.
- **Accessibility.** Light and dark themes, large text, screen readers and a Reduce motion switch.
  The app itself speaks English and Russian.

You study one language. You choose it at the start and can change it only while the app has no
lessons and no drafts. There is no sync between devices: the backup file moves your data.

## Where your data goes

OpenPagelex has no server, no accounts and no analytics. Your lessons live on your phone. The app
sends something only when you use AI, and it goes straight to the provider you chose. If you back up
your iPhone to iCloud or a computer, that backup can include your lessons too.

| Data | Stays on your phone | Leaves it |
|---|---|---|
| **Page photos** | Until you save the lesson, then they are deleted | The cropped photos, without the place and time they were taken, each time you tap Send |
| **Words and translations** | Yes | For a new text: the words of that lesson with one translation each, after you tap Send. For the Gemini voice: see “Voice” below |
| **Texts** | Yes, the ones you save | The AI writes them, so its provider has them too. Google can keep a new text for a while, see below |
| **Voice** | Yes, recordings are kept for offline use | With your phone’s voice, nothing. With the Gemini voice, a word without a recording when it is played, also when a review plays it by itself, or up to 15 words per request when you download a lesson. In a text, a tap on a word may send up to 15 words of the lesson in one request, only if you have agreed to that. A whole text only after a separate consent, when you tap its speaker |
| **Notes and progress** | Yes | Never |
| **AI keys** | In Keychain or Keystore | Each key only to its own provider. Never in a backup |
| **Backup file** | Wherever you save it | Only if you share it yourself |

**About texts from Google.** The recommended Google models write texts in the background. Google keeps
the request and the text until the app gets the text or you cancel, usually a few minutes, and then
the app asks Google to delete them. If that fails, Google keeps them longer:
[SECURITY.md](SECURITY.md#what-the-app-sends) says how long, and lists every request the app makes.

**About Google’s free plan.** Google may use the photos, words and texts you send to improve its
products, and people may read them. Crop out anything personal. Google’s terms also require you to be
18 or older and ask for a paid plan when an app is offered to people in the EEA, Switzerland or the
UK. Read [the terms](https://ai.google.dev/gemini-api/terms) before you get a key.

## What it is — and isn’t

| It is | It isn’t |
|---|---|
| A way to remember the words of your textbook | A course or a teacher. It doesn’t explain grammar or check your speech |
| A helper that reads the page for you | Always right. AI makes mistakes, so check the words against the book |
| An app you install from a file on Android and build yourself for iPhone | An app from the App Store or Google Play |
| Words on one phone, with a backup file | Sync between devices |
| One language to learn, with as many translations as you need | Several courses at the same time |
| An early version, made in the open | A finished product with a support team |

## Questions

<details>
<summary><b>Which AI model should I choose?</b></summary>

Start with the one the app has already chosen. For photos and texts these are `gemini-helium` from
Google, `claude-sonnet-5-6` from Anthropic and `gpt-6.2-sol` from OpenAI. You can pick another
model from the list in the app; the recommended ones are marked. The livelier voice works only with
Google Gemini. It has a model of its own, `gemini-3.8-flash-lite-tts` until you pick another one.

</details>

<details>
<summary><b>How much does it cost?</b></summary>

The app is free, and so is the Apple ID you need for an iPhone. AI is paid for by you, straight to
the provider. Google’s free plan is enough to start, but it has a limit. Anthropic and OpenAI charge
for what you use, so check their prices first. Without AI there is nothing to pay.

</details>

<details>
<summary><b>Does it work without AI?</b></summary>

Yes. You type the words and translations in, and reviews, exercises, levels and backups work as
usual. The phone reads the words with its own voice. You won’t have words from photos, new texts or
the Gemini voice.

</details>

<details>
<summary><b>Does it work without the internet?</b></summary>

Yes, for studying. Reviews, exercises, saved texts, downloaded audio and the phone’s own voice work
offline. You need the internet to find words in photos, to write a new text and to record a word or a
text with the Gemini voice.

Questions by ear need a voice: the phone’s own, or a recording you already have.

</details>

<details>
<summary><b>Why do I have to install it again on an iPhone?</b></summary>

That is Apple’s rule for apps signed with a free Apple ID: they open for 7 days. Install it again over
the old one, and your words stay. Don’t delete the app first. The
[guide](docs/install-ios.md#every-7-days-and-to-update) shows how. On Android there is no such limit.

</details>

<details>
<summary><b>Which languages are there?</b></summary>

80, to learn and to translate into, including those written from right to left. The
[full list](assets/languages.json) is a plain file, so a missing language is easy to add. How well it
works depends on the AI model, and on whether your phone has a voice for the language. The app’s own
menus are in English and Russian.

</details>

### Questions and ideas

Open an [issue](https://github.com/mastekator/OpenPagelex/issues). Please don’t attach photos or text
from real textbooks: they belong to their publishers. Made-up examples are perfect.

## More

- Install: [on an iPhone](docs/install-ios.md), [on an Android phone](docs/install-android.md)
- [Changelog](CHANGELOG.md): what is in each version
- [Roadmap](ROADMAP.md): what comes next, and ideas
- [Security](SECURITY.md): every request the app sends, and how to report a vulnerability
- [Accessibility](ACCESSIBILITY.md): what works, how it was checked and what is missing
- [Contributing](CONTRIBUTING.md): how to build the app and send a change
- [Code of conduct](CODE_OF_CONDUCT.md)

## License

[AGPL-3.0](LICENSE). If you offer a modified version to others, share its source too.

## Third-party data

These parts of the repository were made by others and keep their own licenses:

| What | Where it is | License |
|---|---|---|
| Shantell Sans, the font of titles and buttons | [`assets/fonts`](assets/fonts), [`site/fonts`](site/fonts) | [SIL Open Font License 1.1](assets/fonts/ShantellSans-OFL.txt) |
| Names of languages, based on Unicode CLDR. Some of them are changed | [`assets/languages.json`](assets/languages.json) | [Unicode License V3](assets/languages-UNICODE-LICENSE.txt) |
| Code of conduct, adapted from the [Contributor Covenant 2.1](https://www.contributor-covenant.org/version/2/1/code_of_conduct.html) | [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |

The sounds are not from a library: [a script in this repository](tool/make_sounds.py) computes them.
The packages that the build downloads are listed in [`pubspec.yaml`](pubspec.yaml) and have licenses
of their own.
