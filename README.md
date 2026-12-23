# Nanuchan

An iPhone app in which two people raise one cat together, each from their own phone.

Miso lives in a garden house that follows the real time of day. It gets hungry, sleeps, grows restless and slowly forms a character from how you treat it. There are no scores or streaks, and a quiet week does no harm: Miso is simply glad to see you again.

## Tech

- **App:** Swift 6 and SwiftUI, for iPhone only. Miso and the lettering are drawn in code with `Canvas`.
- **Sharing:** Firebase Realtime Database and anonymous Firebase sign-in, added with Swift Package Manager.
- **Tests:** Swift Testing.

## Run it

You need Xcode 27, an iPhone with iOS 26 or later, and an Apple ID added to Xcode. A free one is enough.

1. Create `Config/Local.xcconfig` with your signing team. Git ignores this file.

   ```
   DEVELOPMENT_TEAM = XXXXXXXXXX
   ```

2. In the target's build settings, change the bundle identifier `com.pratik97179.nanuchan` to one of your own.
3. Open `Nanuchan.xcodeproj`, choose your iPhone and run. The app is landscape only.

Xcode downloads the Firebase SDK the first time. The app does not need a Firebase project to run. Without one, Miso lives on your phone alone.

## Connect Firebase

Only needed for sharing Miso between two phones.

1. Create a Firebase project. The free Spark plan covers what is used here.
2. Under **Authentication**, enable **Anonymous** sign-in.
3. Create a **Realtime Database** in locked mode.
4. Publish the contents of `firebase/database.rules.json` as the database rules. They limit a couple's data to its two members.
5. Add an Apple app with your bundle identifier. Put its `GoogleService-Info.plist` in `Nanuchan/Resources/`. Git ignores this file.

Create the database before downloading the file. Otherwise the file has no `DATABASE_URL`, and you have to download it again.

## Test

Press Command-U in Xcode, or run:

```bash
xcodebuild test -project Nanuchan.xcodeproj -scheme Nanuchan -destination "id=<device id>" -allowProvisioningUpdates
```

`xcrun devicectl list devices` shows the device id.

## Find your way around

| Folder | Holds |
|---|---|
| `Nanuchan/Home` | The garden house, its widgets, and `HomeModel`, which connects care, moods and captions |
| `Nanuchan/Pet` | The rules for hunger, energy, sleep, mood and character, and saving them |
| `Nanuchan/Sharing` | Invite codes, the shared history and the connection to Firebase |
| `Nanuchan/Drawing` | Draws and moves Miso from `Resources/Miso.json`, and paints the lettering |
| `NanuchanTests` | Tests for the house, the pet rules and sharing |
| `firebase` | Database rules |

Miso's state is never stored directly. The app saves a list of care events and works out everything else from it, so needs, mood and character cannot disagree with the history. It also lets two phones that were offline merge their lists without losing or repeating anything.

## Credits

The lettering uses [Caveat Brush](https://fonts.google.com/specimen/Caveat+Brush) under the SIL Open Font License. Its text is in `Nanuchan/Resources/Fonts/CaveatBrush-OFL.txt`.
