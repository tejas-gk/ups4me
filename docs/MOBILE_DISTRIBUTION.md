# Getting the UPS4ME app onto people's phones

Both builds point at the production API (`https://erpapi.ups4me.com`). Staff sign in
with the same email and password they use on the web app at `erp.ups4me.com`.

---

## Android — ready to send today

**Share:** `ups4me-batch13.apk`

Send it over WhatsApp, email, Google Drive, or any file link. To install:

1. Open the file on the phone.
2. Android asks permission to install from this source the first time — allow it.
3. Tap **Install**, then open **UPS4ME** and sign in.

If a phone refuses the install, it is almost always one of two things: an older
UPS4ME build is already installed (uninstall it first), or Play Protect is warning
about an app from outside the Play Store (tap "Install anyway").

---

## iOS — needs an Apple Developer account first

**This is the part that cannot be solved by building a file.** Android lets a phone
install any app you hand it. iOS does not: every app must be signed by a certificate
Apple issued to a registered developer account, and there is no "allow anyway"
override. An unsigned build simply will not launch.

The build in `ups4me-ios-unsigned.ipa` is a complete, working app — it just has no
signature yet. Once you have an Apple Developer account, that signature is added and
the same build becomes installable.

### Pick a distribution route

| Route | Cost | Who can install | What testers receive |
|---|---|---|---|
| **TestFlight** — recommended | $99/year | Up to 10,000 people | An invite link or an email invite |
| **Ad Hoc** | $99/year | Max 100 devices per year, each device registered in advance | A signed `.ipa` file |
| **Apple Developer Enterprise** | $299/year | Your own employees only, unlimited devices | A signed `.ipa` plus an install URL |

**TestFlight is the right choice for franchise staff and QA testers.** It is the iOS
equivalent of sending the APK: you upload one build, invite people by email, and they
install through Apple's TestFlight app. No device IDs to collect, and you can push
updates without re-sending anything.

Ad Hoc only makes sense for a handful of fixed devices, because every single iPhone's
UDID has to be collected and registered before the build is made — add a new tester
and you have to rebuild.

### Steps for TestFlight

1. Enrol in the Apple Developer Program at <https://developer.apple.com/programs/>
   (allow a few days — Apple verifies the organisation).
2. In App Store Connect, create an app record for bundle ID `com.ups4me.ups4meMobile`.
3. On the build machine, open `apps/mobile/ios/Runner.xcworkspace` in Xcode, select
   the **Runner** target → **Signing & Capabilities**, tick *Automatically manage
   signing* and choose the team.
4. Build and upload the signed archive:
   ```sh
   cd apps/mobile
   flutter build ipa --release \
     --dart-define=API_BASE_URL=https://erpapi.ups4me.com/api/v1
   ```
   Then open `build/ios/archive/Runner.xcarchive` in Xcode's Organizer and click
   **Distribute App → App Store Connect → Upload**.
5. In App Store Connect → **TestFlight**, add testers by email. They install the
   TestFlight app and get UPS4ME through it.

Internal testers (up to 100 people on your team) get builds immediately. External
testers (up to 10,000) need a one-time Apple review of the first build, which usually
takes a day or two.

---

## What is in each file

| File | Platform | Signed? | Installs on a phone? |
|---|---|---|---|
| `ups4me-batch13.apk` | Android | Yes (upload keystore required) | Yes |
| `ups4me-ios-unsigned.ipa` | iOS | **No** | Not until signed |

Both are release builds of the same code, pointed at the production API.

### Two notes for whoever maintains the build

- **Release builds require the upload keystore** (`android/key.properties` +
  `android/upload-keystore.jks`, both gitignored). `android/app/build.gradle.kts` now
  fails fast when they are absent; there is no debug-key fallback. Without a keystore,
  generate one before building and keep it safe — changing keys later forces every user
  to uninstall and reinstall, because Android refuses to update an app whose signature
  changed.
- **App icons on both platforms are still the stock Flutter logo.** The UPS4ME logo at
  `apps/mobile/assets/ups4me-logo.png` is used inside the app, not as the launcher
  icon. Worth fixing before this goes to real users on either store.
