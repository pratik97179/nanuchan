# Nanuchan

An iPhone app in which two people raise one child together, each from their own phone.

The child hatches from an egg you choose and open together. It is a cat, a dog, a panda or a penguin, walks upright and lives in a house that follows the real time of day. You feed, bathe, dress, teach and play with it, and it grows from a baby into a toddler and then a little one. Statistics show its needs, its abilities and how much each of you has done.

## Tech

- **App:** Swift 6 and SwiftUI, for iPhone only. The house and the children are drawn by JavaScript that runs inside the app and painted with `Canvas`. The eggs are drawn with Metal.
- **Sharing:** Firebase Realtime Database and Google sign-in, added with Swift Package Manager.
- **Tests:** Swift Testing.

## Run it

You need Xcode 27, an iPhone with iOS 26 or later, and an Apple ID added to Xcode. A free one is enough.

1. Create `Config/Local.xcconfig` with your signing team. Git ignores this file.

   ```
   DEVELOPMENT_TEAM = XXXXXXXXXX
   ```

2. In the target's build settings, change the bundle identifier `com.pratik97179.nanuchan` to one of your own.
3. Open `Nanuchan.xcodeproj`, choose your iPhone and run. The app is landscape only.

Xcode downloads the Firebase SDK the first time. The app does not need a Firebase project to run. Raising a child needs one, because it takes two phones. To see the house without one, add the launch arguments `-Rehearsal little -egg 0` to a debug build.

## Connect Firebase

Needed to raise a child on two phones.

1. Create a Firebase project. The free Spark plan covers what is used here.
2. Under **Authentication**, enable **Google** sign-in.
3. Create a **Realtime Database** in locked mode.
4. Publish the contents of `firebase/database.rules.json` as the database rules. They limit a couple's data to its two members.
5. Add an Apple app with your bundle identifier. Put its `GoogleService-Info.plist` in `Nanuchan/Resources/`. Git ignores this file.

6. Add the file's `REVERSED_CLIENT_ID` to `Config/Local.xcconfig`, so Google can lead back to the app:

   ```
   GOOGLE_URL_SCHEME = com.googleusercontent.apps.XXXXXXXXXX
   ```

Enable Google sign-in and create the database before downloading the file. Otherwise it has no `CLIENT_ID` or `DATABASE_URL`, and you have to download it again.

## Test

Press Command-U in Xcode, or run:

```bash
xcodebuild test -project Nanuchan.xcodeproj -scheme Nanuchan -destination "id=<device id>" -allowProvisioningUpdates
```

`xcrun devicectl list devices` shows the device id.

## Find your way around

| Folder | Holds |
|---|---|
| `Nanuchan/Arrival` | Getting started, choosing an egg and opening it |
| `Nanuchan/Home` | The house on screen, its controls and statistics, and `HomeModel`, which connects them to the child |
| `Nanuchan/Child` | The rules for needs, abilities and growing up, and saving them |
| `Nanuchan/Stage` | The drawings and activities in JavaScript, and what paints them |
| `Nanuchan/Sharing` | Invite codes, the shared history and the connection to Firebase |
| `Nanuchan/Drawing` | Fonts, light and the lettering |
| `NanuchanTests` | Tests for the house, the rules of growing up and sharing |
| `firebase` | Database rules |

The child's state is never stored directly. The app saves a list of events and works out everything else from it, so needs, abilities and age cannot disagree with the history. It also lets two phones that were offline merge their lists without losing or repeating anything.

## Credits

The lettering uses [Caveat Brush](https://fonts.google.com/specimen/Caveat+Brush) under the SIL Open Font License. Its text is in `Nanuchan/Resources/Fonts/CaveatBrush-OFL.txt`.

Boards, meters and numbers use a pixel font that is not part of this repository. Put it in `Nanuchan/Resources/Fonts/Minecraft.ttf`. Without it they use the system font.
