# Install on an Android phone

Download the app as an APK file and open it on the phone. You need Android 7.0 or newer and no
computer. There is no expiry date.

- [Install from a file](#install-from-a-file), and update the same way
- [Switch from your own build](#switch-from-your-own-build), if you built the app before
- [Build it yourself](#build-it-yourself), if you want to change the code or use your own key

## Install from a file

1. On the phone, open the [latest release](https://github.com/mastekator/OpenPagelex/releases/latest)
   and download the file `OpenPagelex-<version>.apk`. Chrome warns that such a
   file might be harmful: check that you are on the page of this repository, then tap Download
   anyway.
2. Open the downloaded file.
3. The first time, Android asks whether this browser or file app may install apps. Allow it. On
   older versions, tap Settings, turn on "Allow from this source" and go back.
4. Tap Install. You can take the permission back later in the phone's settings.
5. Google Play Protect may say that it has not seen this app before. Tap Scan app to send the APK to
   Google for a check, or More details → Install without scanning.

**To update,** [export a backup](#protect-your-data), then download the APK of the new version and
open it. It installs over the old one, and your words and progress stay in place. Do not uninstall
the app first.

If Android says "App not installed" and you built the app on the phone yourself, the two are signed
with different keys. Nothing on the phone has changed: see the next section.

## Protect your data

The database lives only on the phone: Android's automatic backup and phone-to-phone transfer are
turned off for this app. **Uninstalling the app erases the database**, and only an exported backup
brings it back.

To make a backup, open Settings in the app, then under Backup tap Save a copy → Save to files. Save
the file somewhere other than the phone, for example in Google Drive. To bring the data back, tap
Restore from a file in the same place. It replaces everything in the app.

The backup has no drafts, AI keys, photos or voice recordings in it. Save your drafts as lessons
first, and keep your AI key at hand to enter it again.

## Switch from your own build

The APK from a release and a build signed with your own key have different signatures, so one does
not install over the other. You have to uninstall the app, which erases its database:

1. Save your drafts as lessons.
2. Export a backup: Settings → Backup → Save a copy → Save to files. **Save it outside the phone**
   and check that the file is there.
3. Uninstall OpenPagelex.
4. [Install the APK](#install-from-a-file).
5. Go through the first screens of the new app: the backup brings your languages back. Then open
   Settings → Backup → Restore from a file and choose the backup.
6. Enter your AI key again.

**If you built the app from code newer than the latest release,** the release may be unable to read
your backup: it says "This copy needs a newer app" and changes nothing. The file is fine. Keep it and
restore it in the next release, or install your own build again.

## Build it yourself

You build the app on your computer, sign it with your own key and install it over a cable. **Every
update must be signed with the same key as the app on the phone.** An APK from a release does not
install over your build, and your build does not install over a release.

Besides uninstalling the app, two things erase the database here:

- **Losing the signing key or its password.** With a new key you have to uninstall the app first.
- **Installing with Flutter commands.** `flutter install` deletes the installed app together with
  the database, then installs the new one, even when the key is right. `flutter run --release` does
  the same when the update fails, for example because the keys do not match. To install and to
  update, use only `adb install -r`, as in step 3.

If the phone has the early trial build with the ink blobs, uninstall it before the first install.
It is signed with a different key and has no data to keep.

### What you need

- Android 7.0 or newer on the phone.
- Flutter 3.47.9 and the Android SDK. `flutter doctor` should show no problems for Android.
- `adb`, which comes with the Android SDK. If the terminal cannot find it, on a Mac run
  `export PATH="$PATH:$HOME/Library/Android/sdk/platform-tools"`.
- USB debugging on the phone: Settings → About phone, tap "Build number" seven times, then turn on
  "USB debugging" in Developer options. Connect the cable and allow debugging on the phone's screen.

### 1. Create the signing key (once)

```sh
keytool -genkeypair -v -keystore ~/openpagelex.jks -alias openpagelex -keyalg RSA -keysize 2048 -validity 10000
```

Choose a password. The questions about your name can have any answer.

**Save the file `openpagelex.jks` and the password in a second place now**, for example in a
password manager. Never commit them and never send them to anyone.

### 2. Point the build at the key (once)

In the repository folder:

```sh
cp android/key.properties.example android/key.properties
```

Open `android/key.properties` and fill in every line. `storeFile` is the full path to the key file;
`~` does not work there. If the password contains a backslash, type it twice. Git ignores this file.

### 3. Build and install

```sh
flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

`-r` installs over the existing app and keeps its data. If the keys do not match, it refuses and
changes nothing.

Do not use `flutter install` or `flutter run --release` instead: they can erase the database. Plain
`flutter run` is safe: the debug build is a separate app, installed next to the real one.

### Update your build

1. Export a backup from the app: Settings → Backup → Save a copy.
2. Get the new code: `git pull`.
3. Repeat step 3 with the same key. Your words and progress stay in place.

## Common errors

| Message | What to do |
|---|---|
| `INSTALL_PARSE_FAILED_NO_CERTIFICATES` | The APK is not signed: `android/key.properties` is missing. Do step 2 and build again. |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | The installed app is signed with another key: it is another build of yours or an APK from a release. **Do not uninstall it to get past this: that erases the database.** To stay with that app, update it with the original key or with the APK of a new release. To replace it, or if the key is lost, export a backup first, and only then uninstall, install and restore the backup. |
| `INSTALL_FAILED_VERSION_DOWNGRADE` | The phone has a newer version. Update the code and build again. |
| `android/key.properties: … is missing or empty` | Fill in that line of `android/key.properties`. |
| `Keystore file … not found` | `storeFile` must be the full path to the key file, without `~`. |
| `keystore password was incorrect` | Check `storePassword` in `android/key.properties`. |
| `no devices/emulators found` or `unauthorized` | Check the cable and USB debugging, then allow debugging on the phone's screen. |
| `more than one device/emulator` | Run `adb devices` and add the phone's id: `adb -s <id> install -r …`. |
