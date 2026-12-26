# iOS 1.2.1: launch fix for iOS 27

## What broke
Version 1.2.0 (build 55) was built on the EAS `latest` image, which is Xcode 27
with the iOS 27 SDK. Apple now requires apps built with that SDK to use the
UIKit scene life cycle, or iOS 27 closes them at launch, before any app code
runs. This app is on Expo SDK 54, which has no scene support (Expo adds it in
SDK 57 as an opt-in and SDK 58 by default). Result: 1.2.0 closes at launch on
every iPhone running iOS 27, for updates and fresh installs alike. iPhones on
iOS 26 or older, and Android, are not affected by this.

Sources: Expo build image list (docs.expo.dev/build-reference/infrastructure)
and expo/expo issue #46664.

## The fix
Build the same 1.2.0 code with Xcode 26 (EAS image `sdk-54`, iOS 26 SDK) as
version 1.2.1. No feature, content or purchase changes. Apple accepts iOS 26
SDK uploads until its next minimum-SDK date (expected April 2027); before then
the app needs the Expo SDK 58 upgrade.

## Steps (GitHub Codespace, repo root)
1. `git checkout release/1.2.0-content`
2. `git fetch origin fix/ios27-launch-crash`
3. `git checkout FETCH_HEAD -- scripts/ios-launch-guard.js scripts/check_ipa.py scripts/fix-ios-121.sh`
4. `bash scripts/fix-ios-121.sh` (must end with `RESULT: GO` and `DONE`; it also backs the code up to GitHub as `release/1.2.1`)
5. `npx eas-cli@latest build --platform ios --profile production --clear-cache --message "1.2.1 iOS 27 launch fix"`
   (no `--auto-submit`, no `eas update`)
6. Prove the build used Xcode 26:
   ```
   BUILD_ID=<build id from step 5>
   npx eas-cli@latest build:view "$BUILD_ID" --json > /tmp/b121.json
   curl -fL -o /tmp/b121.ipa "$(jq -r '.artifacts.applicationArchiveUrl' /tmp/b121.json)"
   python3 scripts/check_ipa.py /tmp/b121.ipa
   ```
   Must print version `1.2.1` and `RESULT: iOS 26 SDK. Safe to ship.`
7. Upload to TestFlight only: `npx eas-cli@latest submit --platform ios --profile production --id "$BUILD_ID"`
8. Test on an iOS 27 iPhone, installed from TestFlight over 1.2.0 (do not delete the app):
   open, force-quit and reopen 3 times, restart the phone and open, open in Airplane Mode,
   confirm saved history is still there, finish one case, open the paywall without buying.

## After the owner says yes: App Store submission
- App Store Connect > the app > add iOS version 1.2.1, select the tested build.
- What's New: `Fixes a problem that stopped the app from opening on iOS 27. Your saved progress is kept.`
- Automatic release, phased release off. Submit for review.
- Request an expedited review (developer.apple.com/contact/app-store/?topic=expedite) as a critical bug fix.

## Rule from now on
Run `npm run ios:guard` before every iOS build. Never build iOS with `latest`
or any Xcode 27 image until the app is on Expo SDK 58.
