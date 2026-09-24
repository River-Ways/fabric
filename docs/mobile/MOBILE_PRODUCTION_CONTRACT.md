# Avenize mobile production contract

The single authoritative description of what the native Avenize artifact is.
Every value here was read from the native projects and configuration at the
commit this document was written — none is aspirational.

Status vocabulary used throughout: `CLOSED` / `OPEN` / `BLOCKED_EXTERNAL` /
`OWNER_DECISION`. Nothing is "production ready" because it compiles.

Derived from:
`capacitor.config.ts`, `android/app/build.gradle`, `android/variables.gradle`,
`android/app/src/main/AndroidManifest.xml`, `ios/App/App/Info.plist`,
`ios/App/App.xcodeproj/project.pbxproj`, `src/lib/supabase.ts`.

---

## 1. Shared identity

| Item | Value |
|---|---|
| App name | Avenize |
| App / bundle identifier | `com.avenize.app` |
| Capacitor config | `capacitor.config.ts` |
| Capacitor core / cli / android / ios | `^8.5.1` |
| Native plugins | `@capacitor/app` `^8.1.1` (only) |
| Web directory | `dist` |
| `androidScheme` / `iosScheme` | `https` |
| Package version | `1.0.0` |
| Android `versionName` / `versionCode` | `1.0.0` / `1` |
| iOS `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` | `1.0.0` / `1` |
| Production backend | `https://kgsgqvatyleetyquffya.supabase.co` |
| Production hostname (web funnel) | `app.avenize.com` / `avenize.com` |

The three version declarations were **not** in step: `package.json` said `1.0.0`
while both native projects said `1.0`. An artifact that reports a different
version per platform cannot be traced to a source commit, so the natives were
aligned to `1.0.0` and `nativeConfigContract.test.ts` now fails on any
divergence (name and build number).

`@capacitor/app` is the only native plugin, so camera, microphone, file
selection, geolocation and preferences are **not** Capacitor plugins — they are
WebView/Web-platform APIs. See §5.

### Surface classification on device

`main.tsx` sets `data-avenize-surface` so the app-only visual system never leaks
into the public marketing site. It previously decided this from the hostname
alone, and Capacitor serves the native shell from `https://localhost`
(`androidScheme`/`iosScheme` are `https`) — so a shipped app would have been
classified as the **public** surface and the app-only styling would never apply
on device. It now tests `Capacitor.isNativePlatform()` first.

The attribute currently has no CSS consumer, so this was latent rather than a
visible break; it is fixed and pinned by `nativeConfigContract.test.ts` so it
cannot return once the surface styling does land.

## 2. Web → native pipeline

```
npm ci
npm run build            # vite build → dist/
node scripts/verify-native-bundle-env.mjs   # fails if dist cannot reach Supabase
npx cap sync             # copies dist/ → android/…/assets/public + ios/App/App/public
<native build>
```

`scripts/verify-native-bundle-env.mjs` is the gate that stops a build whose
bundle embeds the `placeholder.supabase.co` fallback. It is wired into both
jobs of `.github/workflows/mobile-native-build.yml`. Verified locally: with the
real project URL it passes; without it, it fails with the placeholder reason.

### Traceability

`vite.config.ts` injects `import.meta.env.VITE_GIT_SHA` — CI's `GITHUB_SHA`,
else `git rev-parse HEAD`, else `unknown`. `BetaFeedbackButton` already read
this value; before this change nothing ever set it, so every artifact reported
"development".

Verify an artifact against a commit:

```bash
grep -ro '<commit-sha>' android/app/src/main/assets/public/assets/*.js
```

Verified for the synced trees at `0f48215`: the HEAD SHA is present in
`android/app/src/main/assets/public/assets/index-CKIrKp_4.js` and
`ios/App/App/public/assets/index-CKIrKp_4.js`.

### CI gates on this workflow

Three defects were found in `.github/workflows/mobile-native-build.yml` and
fixed:

1. **No `pull_request` trigger.** The native gates ran only on push to `main`,
   so a change that broke the Android or iOS build was first observed as a
   broken `main`, not on the pull request that caused it. Added (with `src/**`
   to the path filters, which were also missing — a web-only change could not
   previously trigger a native rebuild at all).
2. **Node 22 instead of `.nvmrc` (24.18.0).** The native artifacts were being
   built on a different major than the one the Cloudflare/web build uses. Both
   jobs now use `node-version-file: '.nvmrc'`.
3. **iOS built a workspace that cannot exist.** Capacitor 8 resolves iOS plugins
   over Swift Package Manager, so `cap sync ios` writes
   `ios/App/CapApp-SPM/Package.swift` and never an `App.xcworkspace`. The job now
   builds `ios/App/App.xcodeproj -scheme App`, and
   `nativeConfigContract.test.ts` guards the invocation.

## 3. Android

| Item | Value |
|---|---|
| applicationId | `com.avenize.app` |
| versionName / versionCode | `1.0` / `1` |
| minSdkVersion | `24` |
| targetSdkVersion | `36` |
| compileSdkVersion | `36` |
| Production build | `cd android && ./gradlew assembleRelease` |
| Artifact | `android/app/build/outputs/apk/release/app-release-unsigned.apk` |
| Signed artifact | **none produced** — release signing not configured |
| minify / shrinkResources | `true` / `true` (`proguard-android-optimize.txt`) |
| `debuggable` in release | `false` |

Release block in `android/app/build.gradle` sets `minifyEnabled true`,
`shrinkResources true`, `debuggable false`. Verified in the built APK via
`apkanalyzer manifest debuggable` → `false`.

### Signing — `BLOCKED_EXTERNAL`

`build.gradle` declares **no** `signingConfigs` and no `signingConfig` on the
release build type. The artifact is correctly named `app-release-unsigned.apk`.
Producing a signed APK/AAB requires a keystore plus its aliases/passwords,
which are owner-held secrets. Nothing in the repo requests or stores them, and
none should be pasted into a conversation.

### Permissions (verified in the built APK)

| Permission | Justification |
|---|---|
| `android.permission.INTERNET` | Required — the app is a hosted SPA. |
| `android.permission.CAMERA` | `MeetingCapture` `getUserMedia({video:true})`; capture flows. |
| `android.permission.RECORD_AUDIO` | `getUserMedia({audio:true})`; voice captures. |
| `android.permission.ACCESS_FINE_LOCATION` | Geofenced clock-in / field visits. |
| `android.permission.ACCESS_COARSE_LOCATION` | Same, coarser fallback. |
| `com.avenize.app.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` | Emitted by the AndroidX/Capacitor runtime. |

No `POST_NOTIFICATIONS`, no storage/media permissions, no Bluetooth, no
contacts. Nothing is requested speculatively.

### Deep links

Two `intent-filter`s on `MainActivity`, both `VIEW` + `DEFAULT` + `BROWSABLE`:

| Scheme | Host | Path prefix | Purpose |
|---|---|---|---|
| `com.avenize.app` | `auth` | `/callback` | Auth return (OAuth / magic link) |
| `com.avenize.app` | `checkout` | `/return` | Payment return (see §6) |

Both confirmed present in the release APK manifest.

### Notification behaviour

No push transport is integrated (no `POST_NOTIFICATIONS`, no FCM, no push
plugin). In-app notifications use the existing `NotificationBell` over the
`notifications` table + Supabase Realtime — this is **not** OS push and does
not work while the app is terminated. See §7.

## 4. iOS

| Item | Value |
|---|---|
| PRODUCT_BUNDLE_IDENTIFIER | `com.avenize.app` |
| MARKETING_VERSION / CURRENT_PROJECT_VERSION | `1.0` / `1` |
| IPHONEOS_DEPLOYMENT_TARGET | `15.0` |
| Production build | `xcodebuild -project ios/App/App.xcodeproj -scheme App -configuration Release` |
| CI build target | `-project … -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO` |
| iOS dependency manager | Swift Package Manager (`ios/App/CapApp-SPM/Package.swift`) — **no CocoaPods** |
| Xcode workspace | none — none is generated |
| Signed archive | **none produced** — no Apple signing/provisioning |
| Entitlements file | none present |
| `UIBackgroundModes` | absent |

### Capabilities and URL schemes

`CFBundleURLTypes` declares scheme `com.avenize.app`. Universal Links
(`apple-app-site-association` + `com.apple.developer.associated-domains`) are
**not** configured — only the custom scheme is supported. Do not claim
Universal Link support.

### Permission purpose strings (present, matching real usage)

| Key | Usage |
|---|---|
| `NSCameraUsageDescription` | Capturing receipts/documents. |
| `NSMicrophoneUsageDescription` | Meeting notes / voice updates. |
| `NSPhotoLibraryUsageDescription` | Choosing documents/receipt images. |
| `NSLocationWhenInUseUsageDescription` | Clock-in / field-visit verification. |

No `NSUserTrackingUsageDescription`, no `NSContactsUsageDescription`. No push
(`aps-environment`) entitlement, consistent with §7.

### Signing — `BLOCKED_EXTERNAL`

Real-device and App Store distribution need an Apple Developer account,
certificates and provisioning profiles. The CI job intentionally builds the
simulator target with signing disabled. A simulator build is **not** evidence
of device readiness.

## 5. Native capability matrix

Native behaviour here is WebView-mediated, so "does the platform support it"
means "does the Android/iOS WebView plus our web code support it".

| Capability | Mechanism | Permission gate |
|---|---|---|
| Camera (live video) | `getUserMedia` in `MeetingCapture` | Capacitor `onPermissionRequest` → `CAMERA` |
| Microphone | `getUserMedia` + `MediaRecorder`; `SpeechRecognition` for voice notes | `RECORD_AUDIO` |
| File / image selection | `<input type="file">` in `MeetingCapture`, `Receipts`, `Leads` | Capacitor `onShowFileChooser` |
| Geolocation | Web Geolocation API (clock-in / field visits) | `ACCESS_FINE_LOCATION` |
| Secure session storage | Supabase JS `persistSession` (localStorage in the WebView) | none |

Verified in `node_modules/@capacitor/android/.../BridgeWebChromeClient.java`:
`onPermissionRequest` maps `VIDEO_CAPTURE` → `CAMERA` and `AUDIO_CAPTURE` →
`RECORD_AUDIO`+`MODIFY_AUDIO_SETTINGS`, then grants or denies based on the
user's answer. `onShowFileChooser` is present for file inputs.

### Orphaned capture components — `CLOSED`

`src/components/capture/` (`ImageCapture.tsx`, `VoiceCapture.tsx`,
`AttachmentTray.tsx`, `useAttachmentUploads.ts`) had **no reachable importer** —
`grep -rn "ImageCapture\|VoiceCapture\|AttachmentTray\|useAttachmentUploads"
src/ tests/` matched only those four files. `/app/capture` redirects to
`/app/meetings`, and the live capture surface is inside `MeetingCapture`
(typed note/decision/action, `SpeechRecognition`, `<input type="file">`), with
receipt OCR in `Receipts.tsx`.

The directory was **deleted**: it was a second, unreachable capture surface, and
`AICapture.tsx` documents the product decision that "capture is a meeting
capability, not a standalone workspace". `nativeConfigContract.test.ts` now
asserts the directory does not exist, so it cannot silently return.

## 6. Payment return contract

The browser cannot complete an external payment and reopen the app by itself.
Capacitor sends any non-app-origin URL to the system browser, so after Paystack
redirects to `callback_url` the app is never reopened and the entitlement never
refreshes.

The implemented round-trip:

```
Premium.startPlanCheckout({nativeApp: Capacitor.isNativePlatform()})
  → server appends &nativeReturn=1 to callback_url     (subscription-management edge fn)
  → Paystack redirects the system browser to /app/subscription?reference=…&nativeReturn=1
  → web app (not in the shell) detects nativeReturn=1 and
       window.location.replace('com.avenize.app://checkout/return?reference=…')
  → the shell's appUrlOpen listener routes to /app/subscription?reference=…
  → Subscription verifies via paystack-verify, then refresh()
```

Trust model: the deep link carries only an opaque provider reference. The app
always re-verifies server-side with the caller's own JWT, so a hijacked custom
scheme gains nothing beyond triggering a re-check of the user's own
transaction. The server builds the callback URL; the client only sends a
boolean.

Fallback: if the user pays and reopens the app without the return URL, the
reference remembered at checkout (`avenize-pending-checkout`, 30-minute TTL) is
reconciled on the Subscription page. Only a settled verdict (success/failed) is
surfaced, and the pending entry is cleared once settled — an abandoned checkout
cannot leave a permanent "confirming" banner.

Contract tests: `tests/frontend/lib/nativeCheckoutReturn.test.ts` (17).

Entitlement is still only granted server-side. The client never decides paid.
See `docs/operations/CLIENT_PAYMENT_GATE.md`.

## 7. Notifications — `OPEN`

Not implemented as OS push on either platform:

- No push plugin (`@capacitor/push-notifications` absent; `@capacitor/app` is
  the sole native plugin).
- No `POST_NOTIFICATIONS` (Android 13+) or `aps-environment` (iOS) declaration.
- No FCM/APNs credentials or token-registration code (`grep` for
  `PushNotifications|FirebaseMessaging|APNs|push_token|FCM` across `src/` and
  `supabase/functions/` returns nothing).

What exists is **in-app** notification: `NotificationBell` reads the
`notifications` table with a Realtime subscription. It requires the app to be
running and connected.

Closing this needs a provider (FCM + APNs) and credentials → `BLOCKED_EXTERNAL`
for the transport, with the client wiring as follow-up work. Do not describe
in-app notifications as push.

## 8. Environment and security

Client-side values are public. The bundle must carry only:

- `VITE_SUPABASE_URL` — the project URL.
- `VITE_SUPABASE_ANON_KEY` — the publishable key; **RLS is the boundary**.

Never in the client bundle: `service_role` keys, provider secret keys
(`sk_live_*`), signing material, server-only tokens.

Scanned the built release APK's 184 JS files: zero `service_role`, zero
`sk_live_`/`sk_test_`, zero JWTs matching a service-role shape, zero private-key
blocks. The only `localhost`/`127.0.0.1` hits are a hostname allowlist in our
own code (`avenize.com` / `localhost` are treated as app surfaces) and
library-internal defaults (router, gotrue, workbox) — no development endpoint is
reachable as a backend.

Note the App Store / Play review constraint in `docs/mobile/STORE_RELEASE_GATE.md`:
web subscription checkout must not be exposed inside the app unless the
applicable store payment rule for this distribution model is confirmed. That is
`OWNER_DECISION`, not a code defect.

## 9. What is not proven here

Compiling, syncing and producing an APK proves **IMPLEMENTED**, not TESTED, and
certainly not REAL-DEVICE VERIFIED. The following require hardware or
credentials and remain `BLOCKED_EXTERNAL`:

- Physical Android device install + journey test.
- Physical iPhone install + journey test (needs Apple signing).
- Real payment round-trip on device.
- End-to-end OS push (once a provider exists).
- Signed store artifacts (AAB / IPA).

Covered in `docs/mobile/DEVICE_CERTIFICATION.md`.

## 10. Attendance clock-out — verified against the real database

`clock_out_staff` is the function behind the mobile Clock Out action, so its
behaviour was reproduced against the full migration chain on `postgres:15`
(313/322 migrations apply; see §11 for the 9 pre-existing failures). Results
below are actual function output, not source inspection:

| Case | Result | Verdict |
| ---- | ------ | ------- |
| Same-day, Lagos | `status=present`, `work_hours=9.00`, 0 rows left open | correct |
| Overnight, Lagos (in yesterday 22:00) | `work_hours=4.00`, 0 rows left open | correct |
| Overnight, America/New_York | `work_hours=5.00`, 0 rows left open | correct |
| Overnight double-tap | `duplicate=true`, `work_hours=5.00`, same `attendance_id` | correct |
| Nothing open | raises `NOT_CLOCKED_IN` | correct |
| Abandoned 20 days | raises `STALE_SESSION`, row deliberately left open | correct |
| Closed 5 days ago | raises `NOT_CLOCKED_IN` (not a false duplicate) | correct |
| Cross-tenant (Lagos staff, NY row) | raises `NOT_CLOCKED_IN`, NY row untouched | correct |
| Privileges | `anon=false`, `authenticated=true` | correct |

The overnight double-tap case was a **real defect found in this pass**, not a
hypothetical. The overnight repair resolved the *open* session by state but left
the *duplicate* lookup date-keyed (`and date = v_local_date`). Because an
overnight shift closes a row dated to the check-in day, the date-keyed duplicate
lookup found nothing and raised `NOT_CLOCKED_IN` for exactly the shift the
migration exists to fix. `src/pages/Attendance.tsx` renders that as "There is no
active work session to check out." — a misleading error on a session that had
just closed successfully.

Fixed by resolving the duplicate by `check_out_at` recency, bounded by
`v_max_hours` so a session closed days ago is honestly reported as
`NOT_CLOCKED_IN` rather than as a duplicate. The now-unused `v_local_date` was
removed so the date-keyed lookup cannot return.

Business timezone: the client reads `attendance_policies.timezone` via
`useAttendanceTimezone` and mirrors the SQL `coalesce(..., 'Africa/Lagos')`
exactly (`src/lib/businessTimezone.ts`). It does not assume Lagos — the
America/New_York case above exercises the non-Lagos path server-side.

## 11. Migration chain — 9 pre-existing failures, not caused by mobile work

Applying the full chain on a clean `postgres:15` + `ci_shim`:

- this branch: **313 applied / 9 failed** (322 files)
- `origin/main`: **312 applied / 9 failed** (321 files)

The same 9 files fail on both. None is touched by this branch, and the objects
they depend on are never created by any migration
(`integrity_dependencies`, `record_financial_audit`,
`verify_business_os_journeys` all have zero `create` statements across the
chain). They are missing-dependency cascades, pre-existing on `main`.

Two contributing conditions worth recording:

- **Six duplicate migration timestamps** exist (`20260909223000`,
  `20260909230000`, `20260909235900`, `20260910000500`, `20260910003000`, `zz`).
  `supabase.migration.naming` is `severity: P3, blocking: false`, so this does
  not gate CI. Renumbering was deliberately **not** attempted: the risk of
  double-applying to the live database outweighs the benefit while the affected
  files are unapplied.
- The `migration-test` job runs with `ON_ERROR_STOP=1` and `exit $FAIL`, so any
  migration error fails that job. This is a real standing red on `main`, not
  something introduced here.

## 12. Android release signing — verified absent

`android/app/build.gradle` declares `applicationId "com.avenize.app"`,
`versionCode 1`, `versionName "1.0.0"`, and takes `minSdk`/`targetSdk`/
`compileSdk` from `variables.gradle` (24 / 36 / 36). It contains **no
`signingConfigs` block at all** — the release build type is unsigned. Release
signing therefore remains `BLOCKED_EXTERNAL` pending a keystore and its
credentials; no keystore, password or key material is committed or requested.

Build outputs (`android/app/build/`, `android/.gradle/`) are present in the
working tree but **not tracked** (0 of 54 tracked Android files are artifacts),
so no build output is shipped in the repository.
