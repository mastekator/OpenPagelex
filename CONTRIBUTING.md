# Contributing

Bug reports, ideas and pull requests are welcome. By taking part you agree to the
[code of conduct](CODE_OF_CONDUCT.md).

## No textbook content

**Never add photos, scans, PDFs, texts or word lists from a textbook**: not in code, tests, issues,
pull requests or screenshots. They belong to their authors and publishers. Use made-up words and
sentences instead.

CI rejects images and PDFs outside the app icon folders and `assets/brand/`.

## Before you start

- For a small fix, open a pull request right away.
- For a bigger change, open an issue first, so that we can agree on it before you spend time. The
  [roadmap](ROADMAP.md) shows what is planned.
- Report a vulnerability [privately](SECURITY.md), not in an issue.

## Build the app

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.47.9, plus Xcode for iPhone or the
Android SDK for Android.

```sh
flutter pub get
flutter run
```

This is for a simulator or an emulator.

To install the app on your own phone, follow the guide for [iPhone](docs/install-ios.md) or
[Android](docs/install-android.md). Read the part about your data first: some commands delete it.

## Run the checks

CI runs the same three, and builds the app:

```sh
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
```

You do not need an AI key: the tests use a fake client.

## The site and the demo in a browser

The site is plain HTML, CSS and JavaScript in `site`. Its demo is the same app: it starts in a
browser from `lib/demo/main.dart`, inside the page of `web`, with the lesson and the recordings of
`site/demo`. CI builds it all and opens it in Chrome:

```sh
python3 tool/build_site.py
python3 tool/check_site.py
```

`python3 tool/check_site.py --serve` shows it at http://127.0.0.1:8000/OpenPagelex/. The app for
phones must not import anything from `lib/demo`. If a color of the app changes, change it in
`site/tokens.css` too.

The demo has no files, no AI and no settings of the phone. A button that needs them calls
`AppScope.ifInApp`: a phone goes on, the demo says that this part is in the app.

Esc without an open panel sends `leave` to the page around the demo by `postMessage`, so that it takes
the keyboard back. "Install the app" opens `../#install`.

### Publish the site

This part is for maintainers. A published release updates https://mastekator.github.io/OpenPagelex/ by
itself: the workflow [Site](.github/workflows/site.yml) builds the site from the tag, checks it as in a
pull request and publishes it. The tag must be `v` and the version in `pubspec.yaml`.

To publish by hand, open Actions → Site → Run workflow and choose a branch or a tag. To bring an older
site back, choose the tag of its release.

If a run fails, the site that was there stays, and the APK of the release is not affected. Open the run
to see the step:

- **build**: the version, the build or the check. If it was the network, choose "Re-run failed jobs".
  If it is the code, fix it in `main` and run Site by hand from `main`. Do not move the tag.
- **publish**: GitHub Pages must be on, with "GitHub Actions" as the source, and the environment
  `github-pages` must allow the branch `main` and the tags `v*`. Then run Site by hand again.

## Pull requests

- Write code, comments, commits and pull requests in English.
- Keep one change in one pull request, and make it as small as it can be.
- Explain what changed and how to check it. The template has a checklist.
- `Closes OPL-` in the template and `OPL-` numbers in titles are for the maintainers' own tracker.
  You do not need them: delete that line.
- Test logic that is not trivial.
- Take colors, sizes and text styles from `lib/theme/theme.dart`.
- Languages are data in `assets/languages.json`. Do not write a language into the code.
- Texts of the interface are in `lib/l10n`, in English and Russian. Both files need the same keys.
- Never commit AI keys, signing keys or your own signing values.

## License

The project is under [AGPL-3.0](LICENSE). Your contribution is accepted under the same license.
