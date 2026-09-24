# Avenize mobile device certification

Tracks what has actually been verified, on what, and what still needs hardware
or credentials. Read with `MOBILE_PRODUCTION_CONTRACT.md`.

The distinction this document exists to preserve:

| Level | Means |
|---|---|
| IMPLEMENTED | The code/config exists in the repository. |
| TESTED | Exercised locally/CI with reproducible evidence. |
| REAL-DEVICE VERIFIED | Installed and operated on physical hardware. |
| PRODUCTION VERIFIED | Exercised against the live production backend. |

Passing build/typecheck/unit tests proves IMPLEMENTED and, at best, TESTED. It
is not device evidence. No row below may be marked CLOSED on compile success.

Environment used for this pass: Linux container, Node 24 (`.nvmrc`), JDK 21,
Android SDK (platform-tools, android-36, build-tools 36.0.0) installed into a
user-writable root at `$HOME/android-sdk`, no macOS host, no Xcode, no Apple
account, no Android keystore, no physical device. Android builds and APK
inspection are therefore fully reproducible here; every real-device row is
`BLOCKED_EXTERNAL`, and all iOS native steps are `BLOCKED_EXTERNAL` because
Xcode is macOS-only.

---

## 1. Build evidence (TESTED)

| Step | Command | Result |
|---|---|---|
| Dependencies | `npm ci` | ok |
| Typecheck | `npx tsc -b --force` | 0 errors |
| Unit tests | `npx vitest run` | 926 passed / 86 files |
| Web build | `VITE_SUPABASE_URL=… VITE_SUPABASE_ANON_KEY=… npx vite build` | exit 0 |
| Bundle env gate | `node scripts/verify-native-bundle-env.mjs` | OK — real project URL, no placeholder |
| Capacitor sync | `npx cap sync` | android + ios synced |
| Android debug | `./gradlew assembleDebug` | `app-debug.apk` (13,745,277 bytes, sha256 231080aab48b2b95…) |
| Android release | `./gradlew assembleRelease` | `app-release-unsigned.apk` (9,417,246 bytes, sha256 65b5eb55d1db841a…) |
| Release signature | `apksigner verify --print-certs` | DOES NOT VERIFY (unsigned) |
| Design constitution | `python3 scripts/check_design_constitution.py` | PASS (92 files, baseline 127) |
| Schema drift | `python3 scripts/check_schema_drift.py` | OK (242 tables, 24 RPCs, 4 buckets) |
| Pricing constitution | `python3 scripts/check_pricing_constitution.py` | HOLDS |
| Production backend | `APP_URL=https://fabric-eta.vercel.app bash scripts/verify-production.sh` | 44/44 PASS — PRODUCTION READY |
| Store readiness | `node scripts/store-readiness.mjs` | 25/25 static checks |
| Packaged bundle boot | `node scripts/apk-boot-smoke.mjs` | PASS — 7041 chars rendered, 0 console errors |
| Mobile layout audit | `node scripts/mobile-ui-audit.mjs` (vs local dist server) | P0=0 P1=0 across 25 page/width combos |
| Mobile tap targets | `npx playwright test tests/ux/tap-targets.spec.ts` | 4/5 pass (5th was the fixed occlusion defect) |
| Cookie banner reachability | `npx playwright test tests/ux/cookie-banner-reachability.spec.ts` | 3/3 pass; negative-tested 3/3 fail |

Artifact facts read from the built release APK with `apkanalyzer`:

- `debuggable=false`, `applicationId=com.avenize.app`, `versionName=1.0.0`,
  `versionCode=1`, `minSdk=24`, `targetSdk=36`.
- 5 permissions only (INTERNET, CAMERA, RECORD_AUDIO, FINE/COARSE_LOCATION) +
  the runtime's own receiver permission.
- Both deep-link intent-filters present (`auth/callback`, `checkout/return`).
- 248 bundled web files; the embedded bundle carries the real Supabase project
  URL and one publishable key, and zero `placeholder.supabase.co` references.

### 1a. Independently reproduced on this pass (not carried over)

The figures above were re-derived from scratch rather than trusted. Toolchain
installed for the purpose: OpenJDK 21.0.12 (`openjdk-21-jdk-headless`) to match
CI's Java 21, Android SDK `platforms;android-36` + `build-tools;36.0.0` +
`platform-tools` into a user-writable root.

| Step | Command | Result |
|---|---|---|
| Debug APK | `./gradlew assembleDebug` | `BUILD SUCCESSFUL in 1m 8s`, 13,599,783 bytes |
| Release APK | `./gradlew assembleRelease` | `BUILD SUCCESSFUL in 44s`, 9,417,114 bytes |
| Application ID | `apkanalyzer manifest application-id` | `com.avenize.app` |
| Version | `apkanalyzer manifest version-name` / `version-code` | `1.0.0` / `1` |
| SDK levels | `apkanalyzer manifest min-sdk` / `target-sdk` | `24` / `36` |
| Permissions | `apkanalyzer manifest permissions` | INTERNET, CAMERA, RECORD_AUDIO, ACCESS_FINE_LOCATION, ACCESS_COARSE_LOCATION + `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` |
| Release signing | `apksigner verify --print-certs` | `DOES NOT VERIFY` — `Missing META-INF/MANIFEST.MF` |
| Bundle backend | unzip APK, grep `assets/public/` | `https://kgsgqvatyleetyquffya.supabase.co`, zero placeholder refs |
| Bundle secrets | grep for `service_role`, `sk_live_`, `PAYSTACK_SECRET`, `RESEND_API`, `whsec_` | 0 hits |
| Provenance | grep the APK bundle for HEAD SHA | `c277d71f0921db9602f6b070e08c30140c6cd994` = HEAD |

Two of these are worth stating plainly:

- **Release signing is genuinely absent, not merely undocumented.** `apksigner`
  rejects the artifact outright. The signing gap is proven by tool output, so
  it stays `BLOCKED_EXTERNAL` rather than being assumed.
- **A credential-less build silently ships the placeholder backend.** Building
  without `VITE_SUPABASE_URL`/`VITE_SUPABASE_ANON_KEY` produced an APK whose
  bundle contained `https://placeholder.supabase.co` — an app that installs
  cleanly and cannot reach any backend. `scripts/verify-native-bundle-env.mjs`
  catches exactly this (`FAIL`, rc=1) and is wired into the native build jobs
  ahead of Gradle, so the broken artifact cannot be published by CI.

### 1b. Live production backend — PRODUCTION VERIFIED

Run against the live deployment with no credentials supplied (the script
self-calibrates the project URL and publishable key from the served bundle):

```
APP_URL=https://fabric-eta.vercel.app bash scripts/verify-production.sh
```

```
Checks passed: 44 | Checks failed: 0 | Not confirmable: 0
RESULT: PRODUCTION READY
```

Coverage: Auth, Database, RPC contracts, Client workflow tables, Ops
intelligence, Payments (`request_plan_payment`, `plan_price_cents`,
`plan_price_usd_cents`, `my_payment_request`; edge functions
`subscription-management`, `paystack-webhook`, `paystack-verify`), Email
(`queue_email`; `email-service`, `resend-webhook`, `send-welcome-email`),
Platform functions (`api-gateway`, `ask-avenize`, `parse-intent`,
`execute-automation`, `dispatch-webhooks`, `capture-process`), and the SPA
shell. This supersedes the historical "live DB lags the migration chain" note:
the live database and edge functions are deployed and serving.

This is backend verification against production. It is **not** device evidence
— the app itself has still not run on physical hardware.

## 1c. Mobile UX defect found and fixed (P1, real-device-equivalent evidence)

Tapping the mobile audit properly (Playwright chromium installed, local SPA
server) surfaced one genuine defect that source review had missed.

**Symptom.** On a 375x667 viewport the cookie consent banner is 391px tall
(~59% of the screen). Because it is `position: fixed` at the viewport bottom,
it sat directly on top of the signed-out entry points:

| Route | Previously blocked |
|---|---|
| `/login` | Sign in, Forgot password, Sign in with a passkey, Set up your business |
| `/forgot-password` | Send reset link, Back to sign in |
| `/signup` | Continue with GitHub |
| `/pricing` | Nigeria/NGN, International/USD, Monthly, Yearly |

On `/forgot-password` the page had **0px** of spare scroll height, so the
controls could not be scrolled out from under the banner at all — a password
reset was unreachable with cookie consent pending. `elementFromPoint` at the
centre of "Sign in with a passkey" returned the banner's "Reject All" button,
and Playwright's real click timed out: occlusion, not just visual overlap.

**Fix.** `CookieConsent` now measures its own rendered height and publishes it
as `--cookie-banner-space` on `<html>` (kept live via `ResizeObserver`, removed
on dismissal). `body` consumes it as `padding-bottom`. The mobile media query in
`index.css` previously overwrote `body { padding-bottom }` and silently
discarded the reservation, so it is now additive
(`calc(var(--cookie-banner-space, 0px) + env(safe-area-inset-bottom))`). The
banner also carries `max-height: calc(100dvh - 1rem)` plus internal scrolling so
it can never exceed the viewport on its own.

**Result.** All previously blocked controls are clickable, and every page has
scroll room past the banner: `/login` overflow 11px -> 402px,
`/forgot-password` 0px -> 391px, `/signup` 476px -> 867px.

**Regression guard.** `tests/ux/cookie-banner-reachability.spec.ts` (3 tests)
asserts the reserved padding covers the banner height, that the page remains
scrollable past it, and that each primary CTA passes a real
`click({ trial: true })`. Negative-tested: with the reservation reverted the
suite fails 3/3 and passes 3/3 once restored.

This is browser-equivalent mobile evidence at a real phone viewport. It is still
not physical-device evidence.

## 1d. Additional closure evidence re-derived at HEAD 10d06d6

Re-checked rather than carried over, because the previous report predates the
cookie-banner fix and the artifact rebuild.

| Fact | How verified | Result |
|---|---|---|
| Release signing absent | `grep signingConfig android/app/build.gradle` | no `signingConfig` block at all — release uses no key; `apksigner verify` = `DOES NOT VERIFY` / `Missing META-INF/MANIFEST.MF` |
| Release hardening real | `aapt2 dump badging` on release APK | `com.avenize.app` 1.0.0/1, `targetSdk 36`, not `application-debuggable`; `minifyEnabled true`, `shrinkResources true`, `debuggable false`, `proguard-android-optimize.txt` |
| iOS project facts | `grep` project.pbxproj / Info.plist | bundle `com.avenize.app`, `MARKETING_VERSION 1.0.0`, `CURRENT_PROJECT_VERSION 1`, `IPHONEOS_DEPLOYMENT_TARGET 15.0`, URL scheme `com.avenize.app`, **no** `.entitlements` file, **no** `aps-environment` |
| iOS toolchain | `which xcodebuild swift` | neither present — cannot build or sign iOS here |
| Notifications | search `src/`, manifest, Info.plist for push/FCM/APNs | no `PushNotifications` plugin, no APNs entitlement, no FCM config → genuinely not implemented; `OPEN` is the honest state, not a fake pass |
| Deep links | `AndroidManifest.xml` + Info.plist | Android filters for scheme `com.avenize.app` host `auth` prefix `/callback` and host `checkout` prefix `/return`; iOS declares the same scheme. Custom-scheme only — no App Links / Universal Links, so the doc must not claim HTTPS link support |
| Shipped secrets | regex scan of 12,365,715 chars of APK text assets | 0 service-role tokens, 0 provider keys (Paystack `sk_*`, Resend, OpenAI, Anthropic), 0 private-key blocks, 0 Vercel preview hosts. Only the intended public `sb_publishable_…` (4 refs) |
| `localhost` in bundle | traced each hit to its chunk | 3 hits, all third-party library internals (tesseract npm-script string, react-router origin fallback, supabase-js dev default `http://localhost:9999`) — not a shipped endpoint |
| Attendance RPCs live | `POST /rest/v1/rpc/clock_{in,out}_staff` with publishable key | `42501 permission denied` — functions exist on production and correctly refuse anon, rather than being absent |
| Timezone/overnight logic | `vitest run businessTimezone attendanceSession` | 22/22 pass; `20260925000000_overnight_clock_out_repair.sql` keys the close on the check-in row, not today's date, so a cross-midnight shift closes correctly |
| Artifact provenance | embedded SHA vs `git rev-parse HEAD` | both APKs embed `b2ae472` and were rebuilt after that commit landed |

iOS facts above are configuration inspection only. Without Xcode there is no
compiled iOS artifact of any kind, so no iOS row can be more than
`BLOCKED_EXTERNAL` on build.

## 2. Test matrix

Every row needs evidence. Rows without hardware are not "probably fine".

| Test | Android | iOS | Evidence | Status |
|---|---|---|---|---|
| Build | PASS | BLOCKED_EXTERNAL | `assembleRelease` / `assembleDebug`; iOS needs macOS+Xcode | TESTED |
| Release build | PASS | BLOCKED_EXTERNAL | unsigned release APK produced; no iOS release build possible here | TESTED |
| Install | BLOCKED_EXTERNAL | BLOCKED_EXTERNAL | no physical device / no signing | BLOCKED_EXTERNAL |
| Login | BLOCKED_EXTERNAL | BLOCKED_EXTERNAL | requires device; logic covered by unit tests + live RPC probes | BLOCKED_EXTERNAL |
| Session persistence | BLOCKED_EXTERNAL | BLOCKED_EXTERNAL | Supabase `persistSession`; not device-verified | BLOCKED_EXTERNAL |
| Logout | BLOCKED_EXTERNAL | BLOCKED_EXTERNAL | requires device | BLOCKED_EXTERNAL |
| Dashboard | BLOCKED_EXTERNAL | BLOCKED_EXTERNAL | requires device | BLOCKED_EXTERNAL |
| CRM | BLOCKED_EXTERNAL | BLOCKED_EXTERNAL | requires device | BLOCKED_EXTERNAL |
| Projects | BLOCKED_EXTERNAL | BLOCKED_EXTERNAL | requires device | BLOCKED_EXTERNAL |
| Finance | BLOCKED_EXTERNAL | BLOCKED_EXTERNAL | requires device | BLOCKED_EXTERNAL |
| HR | BLOCKED_EXTERNAL | BLOCKED_EXTERNAL | requires device | BLOCKED_EXTERNAL |
| Clock In | BLOCKED_EXTERNAL | BLOCKED_EXTERNAL | date-key logic unit-tested; device path unverified | BLOCKED_EXTERNAL |
| Clock Out | BLOCKED_EXTERNAL | BLOCKED_EXTERNAL | server state-based lookup proven on Postgres; device path unverified | TESTED (logic) |
| Overnight attendance | BLOCKED_EXTERNAL | BLOCKED_EXTERNAL | server state-based lookup proven on Postgres (7 scenarios); device path unverified | TESTED (logic) |
| Timezone | PARTIAL | PARTIAL | `businessTimezone` unit tests prove the client key matches the SQL key across zones; not device-verified | TESTED (logic) |
| Camera | BLOCKED_EXTERNAL | BLOCKED_EXTERNAL | Capacitor grants `CAMERA`; needs hardware | BLOCKED_EXTERNAL |
| Microphone | BLOCKED_EXTERNAL | BLOCKED_EXTERNAL | Capacitor grants `RECORD_AUDIO`; needs hardware | BLOCKED_EXTERNAL |
| Files | BLOCKED_EXTERNAL | BLOCKED_EXTERNAL | `onShowFileChooser` present; needs hardware | BLOCKED_EXTERNAL |
| Network loss | BLOCKED_EXTERNAL | BLOCKED_EXTERNAL | no durable offline queue exists — see §5 | BLOCKED_EXTERNAL |
| Network recovery | BLOCKED_EXTERNAL | BLOCKED_EXTERNAL | same | BLOCKED_EXTERNAL |
| Notifications | OPEN | OPEN | not implemented as OS push — contract §7 | OPEN |
| Deep links | PARTIAL | PARTIAL | filters present in APK + URL parsing unit-tested; not device-verified | TESTED (config) |
| Payment return | PARTIAL | PARTIAL | round-trip implemented + 17 contract tests; live device run pending | TESTED (logic) |
| Error handling | PARTIAL | PARTIAL | in-app error capture wired; device crash path unverified | TESTED (logic) |
| Performance | BLOCKED_EXTERNAL | BLOCKED_EXTERNAL | needs real hardware to measure | BLOCKED_EXTERNAL |
| Accessibility | PARTIAL | PARTIAL | tap-target spec 4/5 pass at 375x667 (44px minimums met); remaining failure was the cookie-banner occlusion defect, now fixed and guarded; full assistive-tool audit needs hardware | TESTED (automated) |

## 3. Real-device evidence

None. No physical Android device and no physical iPhone were available, and no
signing credential exists to install on one.

Per-device record format, to be filled when hardware is available:

```
Device:
OS:
App version:
Build:
Commit:
Tests:
Result:
Evidence:
```

## 4. Attendance timezone

The client previously computed "today" from a hardcoded `Africa/Lagos` while
`clock_in_staff`/`clock_out_staff` compute the row date as
`(now at time zone coalesce(policy.timezone,'Africa/Lagos'))::date`. For a
non-Lagos business inside the offset window these disagreed, so a clock-in that
succeeded could look like it never registered.

Fixed by `src/lib/businessTimezone.ts` + `useAttendanceTimezone.ts`, now used by
`Attendance.tsx` and `AttendanceQuickAction.tsx`. The client mirrors the SQL
`coalesce(...)` exactly, so Lagos behaviour is unchanged and non-Lagos
businesses agree with the server.

Unit tests (`tests/frontend/lib/businessTimezone.test.ts`, 10) pin: Lagos
default, valid/invalid IANA handling, and the midnight boundary for
`Africa/Lagos`, `Pacific/Auckland` (UTC+13) and `America/Los_Angeles`.

Still `BLOCKED_EXTERNAL`: confirming on a device with a non-Lagos business.
The live distribution of `attendance_policies.timezone` cannot be read without
a service-role credential (RLS correctly denies the publishable key), so
prevalence remains unknown — see `ATTENDANCE_TIMEZONE_AUDIT.md`.

### Overnight clock-out — `CLOSED` (code), device run still `BLOCKED_EXTERNAL`

The timezone fix above aligned the *date key*, but a separate defect remained:
`clock_out_staff` located the open session by **today's local date**. An
overnight shift is dated to the previous day, so after midnight there was no
row for "today" and the function raised `NOT_CLOCKED_IN` — the shift could
never be closed. This is a real P0: the employee is stranded with an open
session and no way to end it.

Reproduced against Postgres before the fix (same-day Lagos `CLOSED`; overnight
Lagos and overnight New York both `NOT_CLOCKED_IN`, 1 row left open).

Fixed in two places:

- **Server** — `20260925000000_overnight_clock_out_repair.sql` resolves the open
  session by *state* (`check_in_at IS NOT NULL AND check_out_at IS NULL`,
  newest first) rather than by today's date, so the local-date boundary no
  longer hides it. It keeps a bounded staleness guard
  (`attendance_max_session_hours()`, 24h) so a genuinely abandoned session is
  refused with `STALE_SESSION` instead of being silently closed at an absurd
  duration, and duplicate clock-out stays idempotent.
- **Client** — `src/lib/attendanceSession.ts` resolves the same state from the
  rows already loaded, so the Check Out button is offered after midnight.
  `Attendance.tsx` and `AttendanceQuickAction.tsx` use it. Overnight detection
  compares the session date to the **business-local** today key, not to the
  presence of a today row (which is exactly what is missing after midnight).

Evidence (`CLOSED` = verified, not asserted):

| Scenario | Result |
|---|---|
| Same-day Lagos (regression) | `CLOSED(9.00h)` |
| Overnight Lagos (in 22:00, out 02:00) | `CLOSED(4.00h)`, 0 rows left open |
| Overnight `America/New_York` | `CLOSED(5.00h)` |
| Duplicate clock-out | `duplicate: true` (idempotent) |
| Nothing open | `NOT_CLOCKED_IN` |
| Abandoned 20-day session | `STALE_SESSION`, row stays open |
| `anon` execute privilege | `f` (denied) / `authenticated` `t` |

The migration applies clean and is idempotent on a fresh Postgres (applied
twice, no errors) and is exercised through the real `clock_out_staff` rather
than a paraphrase. Client resolution is covered by
`tests/frontend/lib/attendanceSession.test.ts` (8 tests, including the
after-midnight case where `today` is null).

Device confirmation of the overnight path is still `BLOCKED_EXTERNAL` — the
server logic is proven, the on-device journey is not.

The remaining `Africa/Lagos` literals in `Subsidiaries.tsx` and
`localization.ts` were new-record defaults, not attendance logic; both now
reference `DEFAULT_BUSINESS_TIMEZONE` so the default cannot drift from the SQL
fallback.

## 5. Offline behaviour — honest statement

Avenize does **not** implement durable offline support. There is no request
queue, no local write store, and no background sync. What exists is graceful
network failure: best-effort callers degrade to empty states and errors are
surfaced rather than silently reported as success.

Do not describe this as offline support. Confirming the degradation behaviour on
a device (airplane mode, mid-session loss, recovery) is `BLOCKED_EXTERNAL`.

## 6. Blockers

### Code blockers

| Item | Status |
|---|---|
| Orphaned `src/components/capture/` — unreachable second capture surface | CLOSED (deleted; guarded by `nativeConfigContract.test.ts`) |
| OS push notifications not implemented | OPEN |

### External blockers

| Item | Needs |
|---|---|
| Android signed APK/AAB | keystore + aliases/passwords (owner-held) |
| iOS build/archive/signing | macOS + Xcode + Apple Developer account + provisioning |
| Android real-device certification | physical Android device |
| iOS real-device certification | physical iPhone + signing |
| Real payment round-trip on device | device + live provider credentials |
| OS push end-to-end | FCM/APNs project + credentials |
| Performance / accessibility measurement | real hardware + tooling |
| CI evidence | GitHub Actions runner allocation (see `CI_RUNNER_OUTAGE.md`; jobs currently fail with `runner=null`, `steps=0`) |
| Live traffic verification behind Cloudflare | Cloudflare Under Attack Mode is active; a challenge response is not an application failure and security was not weakened |

### Code blockers closed this pass

| Item | Resolution |
|---|---|
| iOS CI built `App.xcworkspace`, which Capacitor 8 never generates (SPM, no Podfile, never tracked). The job could only fail at `xcodebuild`. | `mobile-native-build.yml` now builds `-project ios/App/App.xcodeproj` and asserts the project directory exists first. |
| `VITE_GIT_SHA` was read by `BetaFeedbackButton` but never set, so every artifact self-reported "development". | `vite.config.ts` injects `GITHUB_SHA` → git → `unknown`. Verified: the release APK embeds `d26b9ba4…`, matching HEAD. |
| Three copies of the `Africa/Lagos` default could drift from the SQL fallback. | `Subsidiaries.tsx` and `localization.ts` now import `DEFAULT_BUSINESS_TIMEZONE`. |

## 7. Closure matrix

| Area | Status | Evidence |
|---|---|---|
| Android build | CLOSED | `assembleDebug` + `assembleRelease` exit 0; APK facts via `apkanalyzer` |
| Android release | BLOCKED_EXTERNAL | unsigned APK built; signing config absent by design |
| Android real device | BLOCKED_EXTERNAL | no hardware |
| iOS build | BLOCKED_EXTERNAL | no macOS/Xcode here; CI builds simulator only |
| iOS release | BLOCKED_EXTERNAL | no Apple signing |
| iOS real device | BLOCKED_EXTERNAL | no hardware/signing |
| Authentication | TESTED | Supabase config verified in bundle; live RPCs reachable; device run pending |
| Core navigation | TESTED | build + routes intact; device run pending |
| Attendance | TESTED (logic) | timezone fix + 10 unit tests; overnight clock-out fix + 8 resolver tests + 7 Postgres scenarios; device run pending |
| Camera | TESTED (config) | `CAMERA` in APK; Capacitor grant path read; device run pending |
| Microphone | TESTED (config) | `RECORD_AUDIO` in APK; device run pending |
| Files | TESTED (config) | `onShowFileChooser` present; device run pending |
| Offline/network handling | TESTED (logic) | graceful degradation only; no durable offline; device run pending |
| Notifications | OPEN | not implemented as OS push |
| Deep links | TESTED (config) | both filters in APK + parser unit tests; device run pending |
| Payments | TESTED (logic) | round-trip implemented + 17 tests; live device run pending |
| UX constitution | CLOSED | design gate PASS (92 files vs baseline 127) |
| Security | CLOSED | clean secrets scan of the release APK bundle; client carries publishable key only |
| Observability | TESTED | in-app error capture wired; commit SHA now embedded for traceability; device crash path pending |
