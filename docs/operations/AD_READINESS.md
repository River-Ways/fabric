# Avenize Ads Readiness — closure matrix

Verified against `main` @ `69604f2a` on 2026-09-24. Every row states what was
independently re-checked in this session. Status vocabulary is fixed:
`CLOSED`, `OPEN`, `BLOCKED_EXTERNAL`, `OWNER_DECISION`. No percentage is given —
a row is only `CLOSED` when its evidence is reproducible.

Two claims are deliberately not made anywhere in this document:
production traffic is not certified because the production host answers a
Cloudflare challenge from this egress, and GitHub CI is not green because no
runner is allocated. Both are recorded as `BLOCKED_EXTERNAL`.

## Gate matrix

| Gate | Status | Evidence | Blocker |
| --- | --- | --- | --- |
| Marketing site | OPEN | `src/pages/LandingEnhanced.tsx` + `Landing.tsx` render locally; build succeeds. No live render observed. | Cloudflare challenge on every production host |
| SEO | OPEN | Meta/OG tags present in `index.html`; no live crawl or index check performed. | Cloudflare challenge; no Search Console access |
| Consent | CLOSED (source) / BLOCKED_EXTERNAL (live) | `fix/consent-persistence`: Consent Mode v2 defaults denied in `index.html`; the component now sends the full state on save AND replays the stored decision on mount. Behaviour test `consentBehaviour.test.tsx` asserts observed `gtag` calls: 2 of 4 fail on unpatched `main`, 4 of 4 pass with the fix. | A real visitor's GA4 receipt cannot be observed through the challenge |
| GA4 | OPEN | `src/lib/ga4.ts` emits; `G-Y3Z19CEEP8` is present in `index.html` and in built `dist/index.html`; consent default block ships in the build. No `/g/collect` request and no Realtime user/session has been observed. | Cloudflare challenge blocks the live page |
| Attribution | CLOSED (source) | `parseAttribution` now captures `utm_term`/`utm_content`/`gclid`/`fbclid`/`ttclid`/`msclkid`; the store keeps first + last touch; checkout forwards them; `sanitizeAttribution` allowlists the new keys (browser stays untrusted); additive migration adds six nullable columns. Unit + store round-trip tests pass. | Live UTM survival through the funnel is unverified (see GA4) |
| Signup | OPEN | `signup_started`/`sign_up` wired in `Signup.tsx`, `AuthCallback.tsx`, `supabase.ts`. No production signup executed. | Cloudflare challenge; no test account |
| Activation | OPEN | `workspace_activated` + `retained_usage` wired in `useUsageTracking.ts` to real module visits. No live activation observed. | Cloudflare challenge |
| Paystack | BLOCKED_EXTERNAL | Full chain present in source: checkout edge fn → webhook → `payment_transactions` → subscription → ledger → `attribution_revenue`. `PAYSTACK_SECRET_KEY` absent from this environment; no production transaction observed. | Production Paystack credential and a controlled test payment |
| Paddle | BLOCKED_EXTERNAL | `paddle-checkout` defaults to **sandbox** unless `PADDLE_ENVIRONMENT` is set. Sandbox success is not production revenue. | `PADDLE_ENVIRONMENT` unset; production Paddle credential |
| Entitlement | CLOSED (source) | `main` `20260924010000_canonical_entitlement_plan_codes.sql` enforces exactly `free,starter,team,business,pro,scale`; `professional`/`growth`→`team`, `enterprise`→`scale` are read-only aliases. `entitlement_granted` now fires on a real free→paid transition, deduped across reloads. | — |
| Dashboard activation | OPEN | Acquisition-route audit only; no dead-end fix landed this session. | Requires live exercise |
| Mobile | BLOCKED_EXTERNAL | Capacitor shell (`com.avenize.app`, `android/` present); `AttendanceQuickAction` is mounted in `BusinessHomeExperience.tsx` so the attendance fix reaches the mobile home. No real-device run. | No device/emulator certification available |
| Attendance | CLOSED (PR #142, local) | `src/lib/presence.ts` is the sole caller of `clock_in_staff`/`clock_out_staff`; offline replay routes through `performPresenceActionWithPayload`; no legacy HR writes; overnight migration present. Regression 18/18. Live journey not exercised. | Live e2e blocked by the challenge |
| Cloudflare production | BLOCKED_EXTERNAL | `app.avenize.com`, `avenize.com` and `/build-revision.json` all return `403` + `cf-mitigated: challenge`. The challenge is not bypassed. | Cloudflare must permit the project's verification path |
| GitHub CI | BLOCKED_EXTERNAL | 13638 runs; every job reports `runner_id 0`, empty runner, 0 executed steps. Reproduced on PR #142 head `2b363b07` and on `19b52532`. Local gates pass; they are not CI proof. | GitHub Actions runner provisioning |

## Local gate results (this session)

| Check | Branch | Result |
| --- | --- | --- |
| `npx tsc -b --force` | `fix/consent-persistence` | 0 errors |
| `npx vitest run` | `fix/consent-persistence` | 84 files / 877 tests passed |
| `consentBehaviour.test.tsx` (negative test) | vs unpatched `main` | 2 failed unpatched, 4 passed with fix |
| `npm run build` | `fix/consent-persistence` | succeeded |
| `check_pricing_constitution.py` | `fix/consent-persistence` | `PRICING CONSTITUTION HOLDS` |
| `check_migration_coherence.py` | `rebase/attendance-142` | `MIGRATION COHERENCE HOLDS` |

## Funnel event ownership (source-verified)

| Event | Emission point | Consent requirement | PII |
| --- | --- | --- | --- |
| `signup_started` | `Signup.tsx` mount | none (no personal data) | none |
| `sign_up` | `supabase.ts` signup, `AuthCallback.tsx` | none | none |
| `business_created` / `onboarding_complete` | `onboarding.ts` on real creation | none | none |
| `workspace_activated` | first authenticated module visit | none | module key only |
| `begin_checkout` | `Premium.tsx` checkout start | none | plan/cycle only |
| `purchase` | `payments.ts` after server verify | none | transaction id only |
| `payment_verified` | `payments.ts` after server verify (deduped) | none | transaction id only |
| `entitlement_granted` | free→paid transition (deduped) | none | plan code only |
| `retained_usage` | later-day module return | none | module + day index only |

All events emit through `src/lib/ga4.ts`, which returns silently when the gtag
bootstrap is absent and accepts no PII.

## What remains before paid acquisition

1. A Cloudflare-permitted way to read the deployed revision and render the live
   site so GA4 receipt, consent behaviour and UTM survival can be observed.
2. One proven production payment chain for the launch market (Paystack/NGN),
   with the resulting `purchase`, `payment_verified` and `entitlement_granted`
   events confirmed in GA4.
3. GitHub Actions runners restored, or an explicit decision to substitute a
   different CI provider, so merges are gated by executed checks rather than
   local runs.
