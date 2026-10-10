# Avenize Adversarial Source Review — 2026-10-10

**Status: RED / NOT APPROVED FOR RELEASE.**  
**Scope:** repository source review and narrow source-pattern rechecks. This document is not a penetration test, runtime certification, legal opinion, or production deployment verification.  
**Branch:** `security/strict-request-validation-and-cloudflare-audit` (PR #435).  
**Base observed:** `main` at `8572d7f0883e27635b053478c1cb4e57bbfeb8b9`.

## Findings remediated on this branch — implementation only

| Finding | Change | Evidence status |
|---|---|---|
| Paddle reference interpolated into PostgREST `.or(...)` filter grammar | Replaced with exact `provider_reference` equality and structured `.contains('metadata', { internal_reference: reference })` lookup. | Source re-fetched; interpolation absent and containment present. Runtime not tested. |
| Any tenant member could request transcription of another staff member's meeting recording | Require organizer (`meetings.staff_id`) or explicit `meeting_participants.staff_id` membership before privileged storage download. | Source re-fetched; organizer/participant checks present. Runtime/database authorization not tested. |
| Any tenant member could read subscription and recent payment ledger through `subscription-management` status action | Move owner/admin gate before status response. | Source re-fetched; gate precedes status branch. Runtime authorization not tested. |
| Any active tenant member could trigger bulk campaign send; concurrent requests could race on a draft campaign | Require owner/admin/manager, strict bounded JSON, allowlist `campaignId`, UUID validation, and conditional atomic claim of draft/scheduled status. | Source re-fetched; role guard and conditional claim present. Runtime concurrency not tested. |
| Campaign delivery could process unrelated queued emails and report queued rows as sent | Campaign sender now calls `email-service` for the exact event IDs it created, records provider-confirmed `sent` outcomes in `sent_count`, and reports failed/pending counts without returning recipient addresses. | Source re-fetched; focused source assertions pass. Delivery, large-campaign behavior, and provider integration remain untested. |
| Security checks lacked explicit guards for the newly identified patterns | Added `audit-campaign-send.mjs`; extended payment and meeting-transcription source audits; wired campaign audit into `npm run security:all`. | Assertions were inspected against current branch source. The scripts themselves have **not** been executed in a functioning runner. |

Relevant commits on the branch include:
- `a9e39a8134ebb2f1c72000c19b3de07b69be999d` — Paddle reference query fix
- `8cd5f8af08416f56b2c9f19afc33f1a189653035` — payment regression guard
- `8fae70560a815c8bdbb2446f449cceb11143f553` — meeting recording authorization
- `396d942b086ac688203851c65b48a56470770aec` — meeting authorization regression guard
- `5aff6665b3e10c11e42a5b400da947e31388388b` — billing status authorization
- `ea8dc87db2e7b7d6734f8a90e0cbb4086d9485a4` — billing authorization regression guard
- `003c710c630934f32bed27b57ea7d40df765144c` — campaign send authorization and atomic claim
- `4a5e0e97e598f604674a06c3040301f02ac7277c` — campaign send source audit
- `c1fc11c8be1b49e26a507ad1ef8b702444835754` — security gate wiring
- `2e70709d106f976b1818d88f05ff743d10bb797c` — campaign-specific delivery processing and truthful send counts
- `2312f2d3891995bc946d0af3d785e3af9267f7db` — campaign delivery regression guard
- `4dc230c657ce75e937dcae4a5340a0b60ca927a7` — audit success summary
- `99e0e4c5b38fc9c6ab6ef4923ad1646bd9798207` — completed campaign batches with failures become `paused`, not misleadingly `cancelled`
- `dad7671bddf8cabaa03f08ccbdc7f3b2af25b3bc` — regression guard for campaign failure status

## Unresolved blockers

### P0 — Execution evidence and release integrity
- GitHub Actions runs associated with the current branch show broad failures. The Type Check job has `conclusion=failure` but `steps=null` and `logs_url=null`; retrieving its log returns `BlobNotFound`. A retry produced the same evidence state.
- This does **not** prove TypeScript failed inside the compiler, and does not prove it passed. Build, unit tests, Deno tests, migration replay, RLS attacks, SAST, dependency review and security battery are not verified by this assessment.
- Issue #382's original escape-corruption patterns were not found in the current copies of its nine named files, but typecheck remains unverified.

### P1 — Campaign delivery correctness (source remediation added; execution unverified)
- The source defect was that `campaign-send` counted created queue rows as `sent` and invoked the global email queue processor, which could process unrelated older events first.
- The branch now dispatches only the exact `email_events` IDs created for the campaign, counts `sent` only when `email-service` returns a confirmed `sent` result, updates the corresponding `email_sends` row, and returns aggregate failure/pending counts without echoing recipient addresses.
- Focused source assertions pass after re-fetch. Actual delivery, large-campaign behavior, provider failures, timeout recovery and the campaign status lifecycle still require executable integration tests. Do not certify Marketing → Revenue as complete yet.

### P0/P1 — Compliance and external facts
- PR #433 still contains `privacy@avenize.com` and `legal@avenize.com` as contact points although mailbox ownership and operational intake are unverified.
- Terms select California law and San Francisco County courts while the legal entity/jurisdiction remain unconfirmed. Founder confirmation and qualified counsel review are required; no legal compliance claim is justified.
- Cookie/GTM/pixel behavior, retention/deletion fulfillment, subprocessors, transfers, production policy routes and official support remain unverified.

### P1 — Other active work
- PR #413's reported base SHA predates current main. Reconcile its full-chain migration and changed diff against current main before approval; PR narrative test results have not been independently reproduced by this review.
- Cloudflare production deployment/live behavior is not established by this source-only assessment.

## Approval decision

**NOT APPROVED.** Keep PR #435 draft and issue #434 open. Source-level remediation is not equivalent to tested remediation. Approval requires actual executable outputs, review of complete diffs, a complete route/table/function authorization matrix, effective RLS/grants evidence, secret/history review, payment webhook/idempotency and entitlement verification, and resolution or explicit acceptance of remaining risks by the authorized owner. Never report blocked or unavailable checks as passes.


## Additional campaign/email delivery defect found during continued closeout

**Finding:** the marketing sender writes `queued` and `failed` into `email_sends.status`, but the original table constraint allowed neither value. This made campaign recipient inserts/updates fail at the database constraint. Separately, the transactional email insert trigger and campaign endpoint can invoke `email-service` concurrently for the same `email_events` row; the service previously used a read-then-send check without an atomic claim, permitting duplicate provider requests.

**Source remediation committed on this branch:**
- `5bc609e4a9b6441b43edd9de6ec281c238ae57b2` — atomically claim queued email events as `processing`; use stable event UUID as Resend `Idempotency-Key`; only transition claimed rows from `processing`.
- `f531e0bae83b0d5c85e80a2cc27d08a441153e87`, later extended by `f2123234f04ddb97de01d6e7a46eecf0f9905d76` — migration allows processing email events and queued/failed campaign send rows; adds a service-role-only `reconcile_email_campaign(uuid)` RPC that computes totals from the recipient ledger.
- `15aaad36352120785c544fe33773bf6ddcd027fc` and `e11eb89e77522bd7efe84a7102229f8d6052f909` — link campaign/send IDs to each event and reconcile from the authoritative send ledger rather than overwriting newer delivery outcomes with stale request counters.
- `e760391a5af59a77ba8ae57a07e0e89ee7b5a92f`, `641b819e87610e86877a3e708846cda3435bfb64` — recover stale processing claims with the same provider idempotency key within the 24-hour provider retention window; ambiguous network timeouts remain pending for safe retry instead of being falsely marked failed.
- `a66bcbfc90bb54a855e8a9b2011897c980d58f87`, `07dd171936de2a059345cf195e33fafcad2fb351`, `0a88efb10c1efa566720f8193c6fe92ef31efc59` — add and wire source-audit assertions for email claims, recovery and campaign reconciliation.

**Evidence boundary:** source patterns have been re-fetched and inspected, and narrow in-memory assertions passed against the fetched text. The repository audit scripts, TypeScript checks, SQL migration replay, concurrency tests, and actual Resend delivery have NOT been executed in a working runner. The campaign/email subsystem remains unverified until those run against a clean migration replay and controlled provider test. The stale-claim recovery depends on the existing scheduled `process` action being invoked; verify that schedule in production before release.


**Follow-up consistency check:** `2fd0321301a0588af09221fdbed4e20024f86064` repaired an escaped-newline syntax defect introduced during the source edit and made transient provider errors retryable; `7f727f229cf7470afa368e22d7c270e8ebc6f247` and `b2c12e4b09b9179247f8464b69638d77694f7490` corrected the email/campaign audit assertions. A subsequent in-memory source-contract check passed 13/13 assertions against fetched branch files. This is not execution of the repository audit scripts, a TypeScript compile, or SQL replay.


**Release-gate truthfulness fix:** `cecc9e89c0e0c6f282336bd40b9ec97c091f093c` changes `scripts/security_launch_audit.py` to exit non-zero when any control is `BLOCKED` or `WARN`, rather than returning success while unresolved controls remain. The audit should remain red until those controls have evidence; this gate change itself has not been executed locally because the repository cannot be cloned in this environment and GitHub Actions exposes no steps/logs for the current head.


**Webhook reconciliation follow-up:** `0227f3ae6c6478b29aac3ece9cb6f03738e16bbd` makes signed Resend delivery webhooks reconcile campaign recipient rows and totals, including already-current duplicate/late events. `fe7b321a0ab68e4211acffee2a8fe2de0362e9c1` adds compare-and-set status updates to prevent concurrent webhook status downgrades; `dbddeb62b5b7031b6374aba1d0c9aaecee4f4833` retries the compare-and-set race and returns 503 if a newer status still cannot be safely reconciled. `8f6917cf0af4cae70dff6894fa5526f8f5d07595` updates the source audit for the webhook contract. A subsequent in-memory source-contract check passed 16/16 checks across the email service, webhook, campaign sender, migration, audits and fail-closed release gate. These are source assertions only, not executable tests or live delivery proof.
