# Avenize mobile store release gate

This document is the release checklist for the native Capacitor application. Store approval is controlled by Apple, Google and each alternative store; source control can only make the submission technically ready and internally tested.

## One mobile application (authoritative decision)

Avenize has exactly **one** mobile application: the Capacitor shell in `android/` + `ios/`, built from the verified web bundle (`src/`), identified as `com.avenize.app`.

A separate Expo/React Native application previously lived under `mobile/`. It was **retired** because it was a second, unshippable application: it could not reach a store (unsigned Android APK, simulator-only iOS, no EAS release channel), it reimplemented four screens of a full ERP without parity, it had no tests, and its Sarah action branch was unreachable in every branch of `parse-intent`'s confidence matrix. Maintaining two mobile applications meant two design surfaces, two release stories and no single answer to "which app is ours".

`scripts/verify-cloudflare-production.mjs` fails if `mobile/package.json` reappears. A second mobile application must not be reintroduced implicitly: it requires its own release gate, distribution path and test suite first.

Capacitor is authoritative because it is the only shell that can actually be submitted, and because it inherits every web fix automatically — including the mobile sign-in fix and the responsive/accessibility work verified in the release closeout.

## Browser installation (phone, tablet and desktop)

The web application is the immediately available installable distribution path while native store access is pending.

- The canonical PWA origin is `https://app.avenize.com`; the marketing site at `https://avenize.com/download/` directs visitors to its app-origin installation page.
- The app manifest declares the app origin, standalone display mode and standard 192px/512px PNG icons.
- The install page supports the browser install prompt where available and provides explicit Safari, Android Chrome, Windows and macOS browser guidance.
- The service worker caches only the versioned application shell/install resources; authenticated API requests remain network-only and must not be treated as offline-readable business data.
- PWA installation does not certify native camera, microphone, background, push, file-system or payment behavior. Those remain subject to native-device tests.

Do not publish a direct APK/IPA download until the artifact is signed, reproducibly built, security-scanned and verified for the exact release SHA. Store submission remains separate.

## iOS

- Bundle ID: `com.avenize.app`
- Build with a currently supported Xcode/iOS SDK combination required by App Store Connect.
- Verify all `Info.plist` permission purpose strings against actual app behavior.
- Verify `PrivacyInfo.xcprivacy` and required-reason API declarations for Avenize and every bundled SDK.
- Provide accurate App Privacy answers and privacy policy URL.
- Provide account deletion in-app through the Avenize deletion-request control plane.
- Do not expose web subscription checkout inside the app unless the applicable Apple payment rule/exception has been confirmed for the exact Avenize distribution model.
- Test camera, microphone, photo library, auth callback, deep links, offline/recovery behavior and keyboard behavior on real devices.

## Android / Google Play

- compileSdk/targetSdk: 36.
- Declare only permissions actually used by the application.
- Complete Play Console Data Safety declarations.
- Provide in-app account deletion and the public deletion resource at `/delete-account.html`.
- Do not expose web subscription checkout inside the app when Google Play Billing is required for the exact paid digital feature flow.
- Run the required closed test before production access when the developer-account policy requires it.
- Test camera, microphone, location, file access, auth callback and push behavior on real devices.

## Samsung / Huawei / Microsoft

Reuse the Android/web artifacts only after checking each store's current submission rules, package requirements, metadata, screenshots, signing and review requirements.

## Commercial separation

The primary acquisition funnel launches on `avenize.com` and `app.avenize.com`.
Mobile stores are a parallel distribution channel. Web billing can remain the primary paid acquisition path while native billing/store-specific rules are certified independently.
