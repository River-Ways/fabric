# Avenize Mobile Store Launch

## Native packaging

- Primary public wordmark: lowercase text-only `avenize`; native app icons use the approved secondary `a` wave mark.
- Generate native icons and splash screens with `npm run mobile:assets:install && npm run mobile:assets` before platform builds. The script sources only `public/brand/avenize-mark-dark.svg`.
- Source generation and simulator builds are not substitutes for real-device icon/splash review.

- iOS bundle identifier: `com.avenize.app`
- Android application ID: `com.avenize.app`
- Capacitor web output: `dist`
- Android target SDK: 36
- Existing native capabilities include camera, microphone and location-aware workflows.

## Apple App Store

Source-controlled checks cover bundle identity, deployment target, permission purpose strings, privacy-manifest presence and the in-app account-deletion control.

Before submission, complete the App Store Connect items:

- build with the currently required Xcode/SDK;
- configure signing and distribution certificates;
- verify `PrivacyInfo.xcprivacy` is included in the App target and audit required-reason APIs for the app and every bundled SDK;
- complete App Privacy declarations and tracking disclosures;
- complete age rating, screenshots, app description, support URL and privacy policy URL;
- provide reviewer notes and a working test account;
- complete native billing/StoreKit handling for any digital subscriptions sold in-app, or keep native purchase functionality disabled while validating an applicable multiplatform-service model.

Apple requires privacy-manifest declarations for covered required-reason APIs and rejects submissions that do not properly describe such usage.

## Google Play

Source-controlled checks cover application identity, target API 36, internet/camera/microphone/location permissions, account deletion UI and Capacitor dependencies.

Before production release, complete Play Console items:

- complete Data Safety declarations;
- provide a privacy policy;
- provide accurate store listing graphics and screenshots;
- complete content rating and app-access declarations;
- provide account-deletion web instructions/resources;
- implement Google Play Billing for digital subscriptions sold through the app where required;
- complete closed testing requirements when the developer account is subject to Google's personal-account production-access rule;
- verify the release on representative Android devices.

## Samsung Galaxy Store

Reuse the Android package after Google/Android release validation. Complete Samsung store metadata, screenshots, testing and review requirements through Seller Portal.

## Huawei AppGallery

Reuse the Android AAB after Android release validation. Complete AppGallery Connect metadata, signing, compatibility checks, pre-release checks and review requirements.

## Microsoft Store / Windows

Use the Avenize web/PWA experience as the Windows distribution surface where appropriate. Package and submit through Partner Center after Windows-specific install, navigation and account-flow verification.

## Paid-plan policy

Native apps must not expose a payment button that silently opens a web checkout without checking the applicable store rule for the platform and market. Web subscriptions remain a separate commerce surface until native billing is explicitly certified.
