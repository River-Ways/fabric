# Avenize Launch Runbook

## Purpose

Operational closeout sequence for paid acquisition. This runbook is intentionally fail-closed: no production evidence is inferred from source code, test fixtures, or prior reports.

## Gate 1 — Delivery
- Confirm `https://avenize.com/` returns the expected marketing response.
- Confirm the exact Vercel Preview URL for the candidate SHA is reachable and renders the login route. Before cutover, separately record that `https://app.avenize.com/login` is still served through the legacy Cloudflare Worker; a challenge 403 remains a current-origin blocker. After approved cutover, verify the same host resolves to the Vercel production deployment.
- Confirm `assets.avenize.com` serves the production asset path.
- If the current Cloudflare origin returns `cf-mitigated=challenge`, classify it as an external delivery blocker and keep launch NO-GO until the approved Vercel production cutover is verified. Never bypass or weaken the challenge to obtain a green test.

## Gate 2 — Acquisition funnel
- Verify consent before marketing pixels fire.
- Verify UTM/first-touch/last-touch persistence.
- Verify landing → signup → business creation → activation events.
- Verify purchase events are emitted only after server-side payment verification.

## Gate 3 — Payments
- Verify Paystack checkout creation with a controlled real transaction.
- Verify provider webhook signature and idempotency.
- Verify ledger status changes to success only from provider evidence.
- Verify subscription and entitlement synchronization.
- Verify failed/abandoned payments do not grant entitlement.
- Verify the Paystack reconciliation scheduler is actually running; the production schedule and a retained successful `cron.job_run_details` execution are now required evidence.
- If scheduler credentials are not available to the database scheduler, keep the gate NO-GO rather than weakening the Edge Function's authentication boundary.
- Classify E2E rows only from durable evidence (reserved `e2e-*@example.com` identity, explicit test metadata, or production-E2E source marker); retain the financial rows and exclude them from customer-revenue reporting.
- Investigate every non-E2E stale processing transaction before launch. Never manually mark a transaction successful. The two previously stale non-E2E rows are now provider-resolved as failed.

## Gate 4 — Auth/security
- Run the seven-leg production auth matrix with authorized test identities.
- Re-run the production RLS attack suite after any schema/security change.
- Verify role escalation and cross-tenant access remain blocked.

## Gate 5 — Global/mobile
- Test exposed languages and locale switching.
- Test dates, numbers, currency and RTL where applicable.
- Test signed Android and iOS builds on physical devices.
- Verify camera, microphone, location, notifications and deep links where used.

## Gate 6 — Support/discoverability
- Verify public privacy/terms/support surfaces.
- Verify robots, sitemap, llms.txt, canonical metadata and JSON-LD.
- Verify support escalation and payment-failure recovery paths.

## Final certification

Paid acquisition is permitted only when every P0/P1 launch-gate row is green with fresh evidence. A code change, deployment, test file, or previous AI-dev report does not substitute for live evidence.


## Meeting smoke

Verify a real native Avenize meeting through:

`join attempt → joined → disconnect/reconnect → left → recording → upload → transcription → report → attendance receipt`

Confirm staff and guest identity are meaningful. Attendance must remain durable even if recording or transcription fails.

## Incident handling

### Payment failure
- Do not manually grant entitlement.
- Capture provider reference and transaction status.
- Inspect webhook, verify and reconcile paths.
- Retry only through the supported payment flow.

### Authentication failure
- Preserve affected user and timestamp.
- Check auth/service evidence.
- Do not disable tenant or role controls as a workaround.
- Reproduce with a dedicated test account.

### Meeting capture failure
- Preserve attendance independently of recording.
- Check recording-media status and upload path.
- Check transcription invocation/status.
- Do not fabricate a transcript or meeting report.

## Acquisition monitoring

Monitor landing visits, signup starts/completions, onboarding completion, activated workspaces, checkout starts, successful/failed payments, entitlement activation, support tickets, authentication errors, meeting/recording failures, and attribution source/campaign.

Any metric without an independently verified source is unknown.

## Human-only actions

Only request these after all repository/database work has been exhausted:

- approve/promote the guarded Vercel Production deployment only after exact-Preview, security, route, authentication and rollback evidence is independently certified;
- resolve the current Cloudflare challenge/allowlist blocker or complete the approved Vercel origin cutover; preserve Cloudflare as rollback and do not weaken WAF controls;
- perform the authorized real Paystack transaction/refund;
- run the physical iOS/Android device pass.


## Deployment-drift gate — canonical checkout

Before payment certification, verify the deployed Edge Function state directly. `subscription-management` is the only checkout creation path. The legacy `subscription-checkout` slug may exist only as an inert HTTP 410 tombstone for stale clients; any 2xx/functional response is a blocking deployment-drift condition. Do not weaken authentication or infer retirement from repository source alone.
