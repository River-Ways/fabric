# Avenize mobile store release gate

This document is the release checklist for the native Capacitor application. Store approval is controlled by Apple, Google and each alternative store; source control can only make the submission technically ready and internally tested.

## One mobile application (authoritative decision)

Avenize has exactly **one** mobile application: the Capacitor shell in `android/` + `ios/`, built from the verified web bundle (`src/`), identified as `com.avenize.app`.

A separate Expo/React Native application previously lived under `mobile/`. It was **retired** because it was a second, unshippable application: it could not reach a store (unsigned Android APK, simulator-only iOS, no EAS release channel), it reimplemented four screens of a full ERP without parity, it had no tests, and its Sarah action branch was unreachable in every branch of `parse-intent`'s confidence matrix. Maintaining two mobile applications meant two design surfaces, two release stories and no single answer to "which app is ours".

`scripts/verify-cloudflare-production.mjs` fails if `mobile/package.json` reappears. A second mobile application must not be reintroduced implicitly: it requires its own release gate, distribution path and test suite first.

Capacitor is authoritative because it is the only shell that can actually be submitted, and because it inherits every web fix automatically — including the mobile sign-in fix and the responsive/accessibility work verified in the release closeout.

## Direct Android distribution (without Google Play)

Avenize may distribute a signed Android APK directly from the public Avenize download page at `/download/`. This is a separate, manual release path; building a QA APK does not publish it.

Before publishing:
- Configure the Android keystore secrets and the pinned `ANDROID_SIGNING_CERT_SHA256` GitHub secret.
- Run the manual signed-release workflow with a `vMAJOR.MINOR.PATCH` version and `publish_android=true`.
- The APK `versionName` is the tag without its leading `v`; `versionCode` is derived monotonically as `major × 1,000,000 + minor × 1,000 + patch`. Public releases accept stable versions only; prerelease suffixes are QA-only.
- The Android artifact is checked with `aapt` for package ID, version name and version code before signature verification and publication.
- iOS signing is an explicit opt-in (`publish_ios=true`) and requires separate Apple signing secrets; Android direct distribution does not depend on Apple credentials.
- The workflow must verify the APK with `apksigner`, compare its signer certificate fingerprint with the pinned secret, and generate a SHA-256 checksum.
- The public GitHub Release must contain only the signed `avenize-android.apk` and its checksum as the stable download assets, with package ID `com.avenize.app`, source commit, version, APK digest and signer digest in the release notes.
- The download page exposes the APK only when it can read both assets and both verification digests from a public release. No debug, unsigned, temporary or unverified APK may be linked.
- Test a clean install and an in-place upgrade on supported Android devices before announcing the release. Confirm Android accepts the update with the same signing certificate.

The PWA route remains available without an app store: open `app.avenize.com/app` in Chrome and use Install app / Add to Home screen. The direct APK route does not require a Google Play account.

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
