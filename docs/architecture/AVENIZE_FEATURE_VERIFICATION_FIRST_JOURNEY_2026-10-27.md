# Avenize Feature Verification — First Journey Review

**Review date:** 2026-10-27  
**Journey:** New customer signup → business creation → workspace  
**Source branch inspected:** `integration/ads-gate-candidate-2026-10-26`  
**Review branch:** `docs/avenize-feature-truth-registry-2026-10-27`  
**Result:** SOURCE PATH PRESENT; END-TO-END AND DEPLOYED STATUS NOT CERTIFIED  
**Ads gate:** NO-GO unchanged

## Evidence inspected

- `src/pages/Signup.tsx` — signup uses Supabase Auth, carries business/profile metadata, handles the email-confirmation state, and calls the shared business-creation helper when a session is available.
- `src/pages/Onboarding.tsx` — six-step onboarding validates required fields, checks for an authenticated session, calls the shared business-creation helper, handles already-member recovery, records best-effort personalization/attribution, and routes to the app after setup.
- `src/lib/onboarding.ts` — centralizes the `create_business_and_owner` RPC call, preflights `resolve_current_user_context`, retries a legacy RPC signature only when the four-argument signature is reported missing, normalizes the RPC result shape, and returns explicit error categories.
- `governance/feature-registry.json` on `main` — onboarding record says `verified-once-live-db-applied` and `blocked-by-unapplied-migrations`.
- `AVENIZE_FEATURE_READINESS_MATRIX.md` on the candidate branch — dated 2026-08-29 and claims onboarding production OK, but its own E2E journey table says the new-customer journey was skipped because a confirmed test account was unavailable.
- `docs/operations/ADS_READINESS.md` on the candidate branch — explicitly requires an authenticated production signup → business creation → first workspace journey before paid acquisition.

## Dimension-by-dimension status

| Dimension | Finding | Confidence / evidence |
|---|---|---|
| Source implementation | Present | Signup, onboarding, and shared RPC helper inspected |
| UI flow | Present in source | Static source review only; no browser journey run |
| Backend contract | Referenced, not currently verified | Calls `resolve_current_user_context` and `create_business_and_owner`; no live signature probe performed |
| Persistence | Not verified | No database writes or live DB probes performed |
| Authorization / tenant isolation | Intended guards present in source contract; not independently certified here | Helper preflight plus documented server-side guard; requires current migration and negative-case tests |
| Email confirmation | Implemented in source; delivery unverified | No real test mailbox journey or delivery check |
| Workspace arrival | Navigation path present; usable first action unverified | No authenticated end-to-end run |
| Production environment | Unknown / blocked pending evidence | No live probes or production changes performed |
| Customer readiness | Not certified | Required end-to-end and environment evidence absent |

## Specific observations and risks to verify

1. The shared helper treats an error from `resolve_current_user_context` as a failed preflight but continues to the canonical creation RPC. This must be tested against the current server-side guard and error contract; the preflight must never be the only duplicate-membership protection.
2. The helper handles a missing RPC signature by retrying without `p_job_title`. Confirm the approved database signature and ensure this compatibility fallback cannot mask genuine schema drift.
3. Onboarding updates user metadata and persists workspace tool selection best-effort. Verify which choices are intentionally advisory and which must persist for the promised first-use experience.
4. The existing readiness matrix cannot support a production-OK claim for new signup because its own journey table says the journey was skipped.
5. The feature registry's unapplied-migrations status is a release blocker until reconciled against the exact candidate and current environment. Do not apply migrations as part of this review.

## Required next verification steps

1. Identify and pin the exact approved candidate SHA; do not assume this branch name is current.
2. Read-only verify the deployed `create_business_and_owner` and `resolve_current_user_context` signatures, relevant migration ledger, and required objects against that candidate. Do not expose secrets.
3. Run automated tests for fresh signup, email-confirmation recovery, expired/missing session, existing-member recovery, duplicate submission, missing RPC, and unauthorized/anonymous calls.
4. In a safe non-production environment with a controlled test mailbox, run signup → confirmation → onboarding → business membership → first meaningful workspace action.
5. Record test artifact, environment, exact commit SHA, migration state, timestamp, and results. Production E2E or real-payment checks remain subject to the existing approval boundary.
6. Only then update each registry dimension. Do not turn source presence or unit-test success into a blanket “fully connected” label.

## Review boundary

This is a source-backed review of one journey, not a live production audit. No production database writes, deployments, merges, or paid services were used. The advertising release remains NO-GO.
