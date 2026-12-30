# Install on an iPhone

You build the app on your Mac and install it over a cable. A free Apple ID is enough. With it the
app opens for 7 days, then you install it again over the old one; your data stays in place.

## Before you start: protect your data

**Export a backup from the app first** if it is already on the phone and has your words in it: open
Settings, then under Backup tap Save a copy → Save to files. Save the file somewhere other than the
phone, for example in iCloud Drive.

To bring the data back after a new install, tap Restore from a file in the same place. The backup
has no drafts, AI keys, photos or voice recordings in it, so save your drafts as lessons first.

These things erase the database or leave you with an empty one:

- **Deleting the app from the iPhone.** The database is deleted with it.
- **Changing the Bundle Identifier.** For iOS that is a different app with an empty database. Choose
  it once, before the first install, and keep it.
- **Running `flutter install`.** It deletes the installed app together with the database, then
  installs the new one. `flutter drive` and integration tests run on the phone delete the app too.
  To install and to update, use only `flutter run --release`.

## What you need

- iOS 15 or newer on the iPhone, and a cable.
- A Mac with Xcode and Flutter 3.47.9. `flutter doctor` should show no problems for Xcode.
- An Apple ID. A free one is enough.

## 1. Create a signing certificate (once)

1. In Xcode open Settings → Accounts and add your Apple ID.
2. Select it, click Manage Certificates, then + → Apple Development.
3. Find your team ID, the 10 characters after `OU=`:

   ```sh
   security find-certificate -c "Apple Development" -p | openssl x509 -noout -subject
   ```

   The code in brackets after your name or email is not the team ID.

## 2. Fill in the signing file (once)

In the repository folder:

```sh
cp ios/Flutter/Signing.xcconfig.example ios/Flutter/Signing.xcconfig
```

Open `ios/Flutter/Signing.xcconfig` and set both values:

- `DEVELOPMENT_TEAM`: the team ID from step 1.
- `PRODUCT_BUNDLE_IDENTIFIER`: your own unique name, for example `com.yourname.openpagelex`. Use
  letters, digits, hyphens and dots. The project's default identifier will not work for you: Apple
  lets only one team use an identifier.

Git ignores this file. Keep a copy of it: every update needs the same two values.

**Do not pick a team or change the identifier in Signing & Capabilities in Xcode.** Xcode writes
them into the project file, where they override yours and can end up in git. If that happened, see
[Common errors](#common-errors).

## 3. Build and install

1. Connect the iPhone, unlock it and tap Trust.
2. Turn on Developer Mode: Settings → Privacy & Security → Developer Mode. The phone restarts. If
   the item is missing, open Xcode with the phone connected and look again.
3. In the repository folder:

   ```sh
   flutter pub get
   flutter run --release
   ```

   If macOS asks for access to the key, enter your Mac password and choose Always Allow.
4. The first time, iOS refuses to open the app. Go to Settings → General → VPN & Device Management,
   tap your Apple ID and trust it. Then open the app from the Home Screen.

When the app is open, press `q` in the terminal. The app stays on the phone.

## Every 7 days, and to update

When the 7 days are over, the app does not open, but its data is still there. **Do not delete the
app.** You can also do this earlier, while it still opens:

1. Export a backup from the app, if it opens: Settings → Backup → Save a copy.
2. To get a new version, run `git pull`. To only renew the app, skip this.
3. Connect the iPhone and run `flutter run --release` with the same `Signing.xcconfig`.

Your words and progress stay in place.

## Common errors

| Message | What to do |
|---|---|
| The app is no longer available (on the iPhone) | The 7 days are over. Install again over the old app, as above. Do not delete it. |
| Untrusted Developer (on the iPhone), or the profile "has not been explicitly trusted by the user" | Trust your Apple ID in Settings → General → VPN & Device Management. The iPhone needs internet for this. |
| The identifier "cannot be registered to your development team because it is not available" | Someone else already uses this identifier. **Before the first install**, choose another one in `Signing.xcconfig`. If the app is already on your phone, do not change it: check that the identifier and the team are the same as in the first install. |
| `No development certificates available to code sign app for device deployment` | Do step 1. |
| `No Account for Team` | Add your Apple ID in Xcode → Settings → Accounts, and check `DEVELOPMENT_TEAM`. |
| `git status` shows a change in `project.pbxproj` after you picked a team in Xcode | Undo it: `git checkout ios/Runner.xcodeproj/project.pbxproj`. This drops all your uncommitted changes in that file. Then set the team only in `Signing.xcconfig`. |
| The maximum number of apps for a free developer profile has been reached | A free Apple ID allows 3 such apps on one iPhone. Delete another one, not OpenPagelex. |
| The iPhone is not in `flutter devices` | Check the cable, unlock the phone, tap Trust and check that Developer Mode is on. |
