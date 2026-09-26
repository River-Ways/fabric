# Avenize Launch Operations Runbook

## Purpose
This runbook is the operator checklist for the first production launch and paid-acquisition monitoring window. It is fail-closed: an unresolved live gate is a stop condition, not something to mark complete from source-code evidence.

## Authoritative surfaces
- Marketing: https://avenize.com
- Application: https://app.avenize.com
- Production database/services: Supabase production
- Production delivery: Cloudflare Worker
- Payments: Paystack for NGN; other provider paths only where the current commercial configuration explicitly enables them.

## Before promotion
1. Confirm the intended `main` commit is the release candidate.
2. Confirm unit, type, localization and UX checks are green.
3. Confirm the Cloudflare production workflow is invoked only through its manual `PROMOTE` gate.
4. Confirm no unresolved P0 security or money issue is being waived.
5. Record the release commit and timestamp.

## Live smoke after promotion
### Marketing
- Open home, pricing and signup.
- Verify canonical URL, robots behavior and primary CTA.
- Verify no private application route is indexable.

### Authentication
Run the seven production journeys: new signup/onboarding, existing sign-in, refresh persistence, OAuth where configured, logout/login, password reset, and authentication rate limiting. Record pass/fail evidence for each.

### Payment
Perform one real, low-value Paystack transaction using an authorized test/customer account: checkout → payment attempt → webhook → subscription → entitlement → module access. Reconcile and refund where appropriate. Do not mark payment readiness from a processing row alone.

### Meetings
Verify a real meeting: join attempt → joined → disconnect/reconnect → left → recording → upload → transcription → report → attendance receipt. Confirm staff and guest identity are meaningful.

## Incident response
### Payment failure
- Do not manually grant entitlement.
- Capture payment reference and transaction status.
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
- Do not fabricate a transcript or report.

### Cloudflare challenge / production unreachable
- Treat the authoritative host as unavailable until verified.
- Do not bypass the challenge by changing the canonical production host.
- Check Cloudflare deployment status and challenge/firewall configuration.
- Resume live certification only after the authoritative host is reachable.

## Acquisition monitoring
Monitor landing visits, signup starts/completions, onboarding completion, activated workspaces, checkout starts, successful/failed payments, entitlement activation, support tickets, authentication errors, meeting/recording failures, and attribution source/campaign.

Any metric without an independently verified source is unknown.

## Rollback principle
Rollback application code for a reproducible release regression when the previous release is known-good. Never use rollback to conceal payment, authorization or data-integrity defects. Database changes require a reviewed forward fix or documented recovery procedure.

## Human-only release actions
- Approve/promote the controlled Cloudflare production release.
- Complete any Cloudflare challenge/allowlist action required by the account.
- Perform the authorized real Paystack transaction/refund.
- Run the physical iOS/Android device pass.

Everything else should be completed and verified before requesting these actions.