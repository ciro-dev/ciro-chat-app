# How to build Ciro for the stores

`tool/build_release.sh` checks the settings first (`.env`, the Android key) and then builds. Raise the number after `+` in `version:` of `pubspec.yaml` for every upload: a store accepts each number only once.

```sh
tool/build_release.sh android --check   # only the checks
tool/build_release.sh android           # build/app/outputs/bundle/release/app-release.aab
tool/build_release.sh ios               # build/ios/ipa/*.ipa
```

Keep the folder `build/symbols` of every published version. Without it nobody can read a crash report of that version.

## Firebase

The project is `ciro-app-ceece`. It has one app for each store: Android `com.ciro.app` and iPhone `com.ciro.app.chinaparts`. You can never change these names after the first upload. To write the settings files again:

```sh
flutterfire configure --project=ciro-app-ceece --platforms=android,ios \
  --ios-bundle-id=com.ciro.app.chinaparts --android-package-name=com.ciro.app
```

It writes `android/app/google-services.json`, `ios/Runner/GoogleService-Info.plist` and `lib/firebase_options.dart`. It needs the Ruby gem `xcodeproj`; with CocoaPods from Homebrew, run `export GEM_PATH="$(brew --prefix cocoapods)/libexec"` first.

On the server set `ANDROID_PACKAGE_NAME=com.ciro.app`, `APPLE_BUNDLE_ID=com.ciro.app.chinaparts`, `IOS_APP_ID=TY73VN2JFG.com.ciro.app.chinaparts` and `APNS_WATCH_TOPIC=com.ciro.app.chinaparts.watchkitapp`.

A phone with the old test app keeps it: the new one is installed next to it.

## Android: the upload key

Google Play knows you by this key. Make it once, on your own computer:

```sh
keytool -genkeypair -v -keystore ~/ciro-upload.jks -storetype PKCS12 \
  -alias upload -keyalg RSA -keysize 4096 -validity 10000
```

`keytool` asks for a password. With PKCS12 the key and the file have the same password.

Then make the file `android/key.properties`:

```properties
storeFile=/Users/<you>/ciro-upload.jks
storePassword=<password>
keyAlias=upload
keyPassword=<the same password>
```

- `storeFile` is a full path, or a path that starts in the folder `android/`.
- Git ignores `key.properties`, `*.jks` and `*.keystore`. Never add them, and never send them in a chat or by email.
- Keep a copy of the key file and its password in a safe place outside this computer, for example in a password manager.
- Without `key.properties`, `flutter run --release` works and uses the debug key. `tool/build_release.sh android` refuses to build then, because Google Play does not accept that key.

## Android: Play App Signing

1. Make the app in the Play Console and upload the first `.aab` to **Internal testing**. Play App Signing is on for every new app: Google keeps the key that signs the app on the phones, and your key only proves that the upload comes from you.
2. If you lose the upload key, ask for a new one in the Play Console (**App signing**, **Request upload key reset**). The app itself is not lost.
3. Copy the SHA-1 and SHA-256 of **both** keys (app signing key and upload key) from that page to the Android app in Firebase, and the SHA-256 of the app signing key to `assetlinks.json` on `ciro.app`. Without them links do not open the app. If the Google Maps key is limited to an app, add the SHA-1 there too.

## iPhone

- Xcode signs with the team of the project (automatic signing). `aps-environment` in `ios/Runner/Runner.entitlements` stays `development`: Xcode writes `production` into the app that it exports for the App Store or TestFlight.
- The App ID in the Apple developer account needs the capabilities Push Notifications, App Groups and Associated Domains. The Apple push key (`.p8`) belongs in Firebase, **Project settings**, **Cloud Messaging**. Never add it to this repository.
- The privacy answers in App Store Connect must agree with `ios/Runner/PrivacyInfo.xcprivacy`.
- `NSLocationAlwaysAndWhenInUseUsageDescription` and `NFCReaderUsageDescription` in `Info.plist` are only there because the packages `geolocator` and `nfc_manager` contain the code for them, and Apple refuses an upload without these texts. The app never asks for the "always" permission and never reads NFC.
- The two screen share extensions take their version from the app (`ios/Flutter/ScreenShare.xcconfig`).

## The branch `dev`: every feature, for TestFlight

`dev` is `prepare-before-prod` plus everything that version 1 leaves out: the wallet, the allowance for children, Ciro Fuel with NFC, and the Apple Watch app. It belongs to the test server of the backend branch `dev`.

- `.env` needs `API_URL=https://dev-api.ciro.app`.
- Raise the number after `+` in `version:` of `pubspec.yaml`, then run `flutter build ipa --release` and upload `build/ios/ipa/*.ipa` with Transporter. Do not use `tool/build_release.sh`: it refuses a test server and the money features.
- The App ID needs the capability NFC Tag Reading, besides those under **iPhone**.
- Use **internal testing** in TestFlight, and never send a build of this branch to App Review.
- New work goes from `prepare-before-prod` into `dev`, never the other way.

## What is left out of version 1

- **Apple Watch app.** Its targets and files are still in the project, but Runner does not build it. To bring it back in Xcode: target Runner, **Build Phases**, add `CiroWatch Watch App` to **Target Dependencies** and to a phase **Embed Watch Content** (destination *Products Directory*, path `$(CONTENTS_FOLDER_PATH)/Watch`) that stands before **Thin Binary**.
- **NFC, only for Ciro Fuel.** To bring it back on Android, remove `tools:node="remove"` from the NFC line in `AndroidManifest.xml`. On the iPhone, change the text of `NFCReaderUsageDescription`, put back the `iso7816.select-identifiers` list and `NSLocationTemporaryUsageDescriptionDictionary` in `Info.plist`, and `com.apple.developer.nfc.readersession.formats` in `Runner.entitlements`. The last version with them is commit `98067f7`.
