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

## Unresolved blockers

### P0 — Execution evidence and release integrity
- GitHub Actions runs associated with the current branch show broad failures. The Type Check job has `conclusion=failure` but `steps=null` and `logs_url=null`; retrieving its log returns `BlobNotFound`. A retry produced the same evidence state.
- This does **not** prove TypeScript failed inside the compiler, and does not prove it passed. Build, unit tests, Deno tests, migration replay, RLS attacks, SAST, dependency review and security battery are not verified by this assessment.
- Issue #382's original escape-corruption patterns were not found in the current copies of its nine named files, but typecheck remains unverified.

### P1 — Campaign delivery correctness
- `campaign-send` counts created queue rows as `sent`, then invokes the global email queue processor with a maximum batch of 100. The processor may work on older unrelated queued events first. Campaigns with more than 100 recipients can therefore be reported as sent even when their own messages remain queued.
- Fixing authorization and duplicate claims does not close this accounting/delivery defect. Do not certify campaign delivery or Marketing → Revenue as complete until event-specific processing, truthful status/counts, and large-campaign behavior are corrected and tested.

### P0/P1 — Compliance and external facts
- PR #433 still contains `privacy@avenize.com` and `legal@avenize.com` as contact points although mailbox ownership and operational intake are unverified.
- Terms select California law and San Francisco County courts while the legal entity/jurisdiction remain unconfirmed. Founder confirmation and qualified counsel review are required; no legal compliance claim is justified.
- Cookie/GTM/pixel behavior, retention/deletion fulfillment, subprocessors, transfers, production policy routes and official support remain unverified.

### P1 — Other active work
- PR #413's reported base SHA predates current main. Reconcile its full-chain migration and changed diff against current main before approval; PR narrative test results have not been independently reproduced by this review.
- Cloudflare production deployment/live behavior is not established by this source-only assessment.

## Approval decision

**NOT APPROVED.** Keep PR #435 draft and issue #434 open. Source-level remediation is not equivalent to tested remediation. Approval requires actual executable outputs, review of complete diffs, a complete route/table/function authorization matrix, effective RLS/grants evidence, secret/history review, payment webhook/idempotency and entitlement verification, and resolution or explicit acceptance of remaining risks by the authorized owner. Never report blocked or unavailable checks as passes.
