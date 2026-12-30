# Install on an Android phone

You build the app on your computer, sign it with your own key and install it over a cable.
There is no expiry date, but every update must be signed with the same key.

## Before you start: protect your data

**Export a backup from the app first** if it is already on the phone and has your words in it: open
Settings, then under Backup tap Save a copy → Save to files. Save the file somewhere other than the
phone, for example in Google Drive. To bring the data back after a new install, tap Restore from a
file in the same place. The backup has no drafts, AI keys, photos or voice recordings in
it, so save your drafts as lessons first.

The database lives only on the phone: Android's
automatic backup and phone-to-phone transfer are turned off for this app.

Three things erase the database, and only an exported backup brings it back:

- **Uninstalling the app.**
- **Losing the signing key or its password.** Android accepts an update only if it is signed with
  the same key, so with a new key you have to uninstall the app first.
- **Installing with Flutter commands.** `flutter install` deletes the installed app together with
  the database, then installs the new one, even when the key is right. `flutter run --release` does
  the same when the update fails, for example because the keys do not match. To install and to
  update, use only `adb install -r`, as in step 3.

If the phone has the early trial build with the ink blobs, uninstall it before the first install.
It is signed with a different key and has no data to keep.

## What you need

- Android 7.0 or newer on the phone.
- Flutter 3.47.9 and the Android SDK. `flutter doctor` should show no problems for Android.
- `adb`, which comes with the Android SDK. If the terminal cannot find it, on a Mac run
  `export PATH="$PATH:$HOME/Library/Android/sdk/platform-tools"`.
- USB debugging on the phone: Settings → About phone, tap "Build number" seven times, then turn on
  "USB debugging" in Developer options. Connect the cable and allow debugging on the phone's screen.

## 1. Create the signing key (once)

```sh
keytool -genkeypair -v -keystore ~/openpagelex.jks -alias openpagelex -keyalg RSA -keysize 2048 -validity 10000
```

Choose a password. The questions about your name can have any answer.

**Save the file `openpagelex.jks` and the password in a second place now**, for example in a
password manager. Never commit them and never send them to anyone.

## 2. Point the build at the key (once)

In the repository folder:

```sh
cp android/key.properties.example android/key.properties
```

Open `android/key.properties` and fill in every line. `storeFile` is the full path to the key file;
`~` does not work there. If the password contains a backslash, type it twice. Git ignores this file.

## 3. Build and install

```sh
flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

`-r` installs over the existing app and keeps its data. If the keys do not match, it refuses and
changes nothing.

Do not use `flutter install` or `flutter run --release` instead: they can erase the database. Plain
`flutter run` is safe: the debug build is a separate app, installed next to the real one.

## Update

1. Export a backup from the app: Settings → Backup → Save a copy.
2. Get the new code: `git pull`.
3. Repeat step 3 with the same key. Your words and progress stay in place.

## Common errors

| Message | What to do |
|---|---|
| `INSTALL_PARSE_FAILED_NO_CERTIFICATES` | The APK is not signed: `android/key.properties` is missing. Do step 2 and build again. |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | The installed app is signed with another key. **Do not uninstall it to get past this: that erases the database.** Find the original key and build with it. If the key is lost, export a backup first, and only then uninstall, install and import the backup. |
| `INSTALL_FAILED_VERSION_DOWNGRADE` | The phone has a newer version. Update the code and build again. |
| `android/key.properties: … is missing or empty` | Fill in that line of `android/key.properties`. |
| `Keystore file … not found` | `storeFile` must be the full path to the key file, without `~`. |
| `keystore password was incorrect` | Check `storePassword` in `android/key.properties`. |
| `no devices/emulators found` or `unauthorized` | Check the cable and USB debugging, then allow debugging on the phone's screen. |
| `more than one device/emulator` | Run `adb devices` and add the phone's id: `adb -s <id> install -r …`. |
