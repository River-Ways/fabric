# Avenize mobile store release gate

This document is the release checklist for the native Capacitor application. Store approval is controlled by Apple, Google and each alternative store; source control can only make the submission technically ready and internally tested.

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
