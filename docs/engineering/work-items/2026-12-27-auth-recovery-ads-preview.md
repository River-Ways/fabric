# Engineering Work Item — Password Recovery and Ads Gate Preview

**Work IDs:** AUTH-RECOVERY-001, ADS-NETWORK-001  
**Governing standard:** ACES-001  
**Orchestration:** ACE-001  
**Status:** IN PROGRESS — implementation and automated Preview verification complete; live staging recovery remains blocked  
**Release state:** NOT RELEASED

## CHEESE — business outcome

A visitor can request a password reset and complete the recovery journey on an isolated Avenize Preview. Marketing measurement works only after affirmative marketing consent, and withdrawal immediately stops further Pixel events. The Preview artifact must contain valid staging Supabase configuration and the intended Meta Pixel ID.

Production traffic, DNS, customer data, payments and the existing Cloudflare Worker remain unchanged.

## Requirements and acceptance

### AUTH-RECOVERY-001 — password recovery

- The recovery request sends its redirect to the same origin that initiated the request: `/auth/callback?type=recovery`.
- The Vercel Preview artifact contains a real Supabase project URL and publishable key; `placeholder.supabase.co` is prohibited.
- The Preview uses the Vercel Preview-scoped staging Supabase project.
- The Supabase redirect allowlist accepts the exact Preview callback URL before the human recovery journey is attempted.
- A staging reset email completes the PKCE exchange, reaches `/update-password`, and successfully updates the test account password.
- Expired, reused and malformed links fail with a clear recoverable message.

### ADS-NETWORK-001 — consent-gated marketing measurement

- The Vercel Preview artifact contains the configured `VITE_META_PIXEL_ID`; missing or malformed values fail the build.
- No Meta Pixel script is injected before marketing consent.
- The initial Pixel state is revoked before initialization; an affirmative marketing choice grants it.
- Consent withdrawal revokes Pixel permission and clears unsent queued marketing events.
- A current-page PageView is emitted on grant, without duplicate PageViews from the route-level tracker.
- Purchase remains restricted to server-verified payment success and is deduplicated per payment reference.
- Analytics-only consent does not grant marketing consent.

## MOUSE — observed problem and root cause

1. The public `app.avenize.com` response is served through Cloudflare, and the JavaScript asset inspected from that origin contains `placeholder.supabase.co`. The auth client therefore has no valid Supabase endpoint; password recovery cannot work on that artifact.
2. The repository's prior `vercel.json` disabled all Git deployments, and its ignore command always returned the Vercel skip status. No current Vercel Preview could be built from the candidate branch.
3. Vercel already has Preview-scoped staging Supabase variables and `VITE_META_PIXEL_ID`, but those values were not reaching the public Cloudflare-served artifact.
4. The consent component updated Google consent signals but did not call the Meta Pixel module when marketing consent changed.
5. The Meta Pixel module used a separate local queue and replayed calls back through its own stub on script load rather than using the standard `fbq.queue`. It also lacked a consent grant/revoke bridge and could lose the PageView when consent was granted after route mount.

**Evidence limitation:** the public asset observation proves the currently served bundle is misconfigured, but the deployed asset is not yet tied to an exact repository SHA. No claim is made about which commit produced it.

## SHORTEST SAFE PATH

1. Enable Vercel Preview builds for non-main branches only; keep `main` disabled and auto-aliasing off.
2. Make the Preview build fail closed on missing Supabase variables, placeholder URLs, missing Pixel ID or an artifact that does not embed the configured ID.
3. Add regression tests for the same-origin password recovery callback.
4. Wire stored and newly saved marketing consent into Meta Pixel's revoke/grant API; use the standard async loader queue and clear unsent events on withdrawal.
5. Validate the Preview artifact, then run a staging recovery journey and browser network capture for consent grant/withdrawal.
6. Do not promote, alias, change DNS or disable the Cloudflare fallback without separate explicit approval.

## MAIZE — implementation in this PR

- Preview-only Vercel configuration and branch-aware ignore command.
- Post-build artifact verifier for Supabase endpoint/key and Meta Pixel ID.
- Cookie consent integration with Meta Pixel grant/revoke.
- Standard asynchronous Pixel queue, current-page PageView handling and withdrawal cleanup.
- Unit tests for deployment policy, artifact integrity, recovery redirect and Pixel consent transitions.

## PROVE — evidence required

| Check | Required evidence | Current state |
|---|---|---|
| Password reset redirect | Unit test asserting exact same-origin callback | PASS — main CI unit tests green |
| Supabase Preview artifact | Post-build verifier on exact Preview SHA | PASS — 195 JS assets, staging endpoint/key and Pixel ID present; no placeholder |
| Preview redirect allowlist | Read-only staging Auth config inspection | BLOCKED — management connector exposes no Auth URL configuration read/write action |
| Staging password recovery | Test mailbox receives link; PKCE exchange and password update observed | NOT RUN — must first allowlist the exact Preview callback and use a disposable mailbox/account |
| Meta Pixel unit contract | Grant, revoke, re-grant, queue clearing and deduplication tests | PASS — main CI unit tests green |
| Meta Pixel network behavior | Browser request capture before consent, after grant and after withdrawal | PASS — real GTM HTTP 200; Pixel absent before opt-in/analytics-only; grant loads Pixel; withdrawal halts further activity; outbound test beacons blocked |
| Production isolation | Confirm no DNS, alias, Worker or production mutation | No production action taken |

## INTEGRATE / RELEASE

- Preview is the only deployment target in scope.
- Vercel production deployment on `main` remains disabled.
- `github.autoAlias` remains false.
- The current Cloudflare Worker and public DNS remain untouched.
- No production promotion, production data mutation, live payment, secret disclosure or paid plan change is authorised by this work item.

## CERTIFY / LEARN

**Highest justified state:** INTEGRATED IN PREVIEW — NOT RELEASED  
**Residual risks:** staging Supabase redirect allowlist and actual end-to-end recovery email delivery remain unverified. Preview is isolated; no production cutover has occurred.  
**Independent reviewer:** pending.
