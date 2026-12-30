> **Deployment-policy update — 30 December 2026:** Vercel is the selected application hosting target. The default `npm run deploy` command creates a Vercel Preview; automatic Git deployment from `main` remains disabled; Production promotion requires the guarded manual script, exact Preview evidence, pre-deployment certification, security-header parity and an exact approved SHA on a clean `main` checkout. The existing Cloudflare Worker remains the current production-serving path and rollback option until that cutover is independently verified and explicitly approved. Older references in this historical closeout record that call Cloudflare the authoritative long-term deployment target are historical and superseded by this policy; they remain evidence of the earlier architecture, not current target selection.

> **Deployment-policy update — 30 December 2026:** Vercel is the selected application hosting target. The default `npm run deploy` command creates a Vercel Preview; automatic Git deployment from `main` remains disabled; Production promotion requires the guarded manual script, explicit approval and independent evidence. The existing Cloudflare Worker remains the current production-serving path and rollback option until that cutover is independently verified and explicitly approved. Older references in this historical closeout record that call Cloudflare the authoritative long-term deployment target are historical and superseded by this policy; they remain evidence of the earlier architecture, not current target selection.

# Avenize Pre-Ads Closeout Execution Board

## Current evidence update — 2026-10-13

**Decision: NO-GO for paid ads.** Code changes and open PRs are not merged verification. This update records the current state of the closeout, not a readiness claim.

### Verified repository and production facts

- The coordinated closeout issue is [#462](https://github.com/akinsify00511-cpu/fabric/issues/462) and remains open.
- Current open PRs at this evidence refresh: #458 signature-token guards; #459 email recovery schedule; #460 public-schema CREATE lockdown; #461 currency fail-closed; #466 payment attribution proof (deferred until last); #467 payment-excluded local verification; #468 pricing visual redesign; #469 checkout return after login/OAuth/MFA/onboarding; #470 attendance session loading/clock-out; #471 SSO provider lookup return; #472 unknown pricing-plan rejection; #473 evidence-ledger refresh; #474 Cloudflare discovery gate.
- Read-only Supabase migration inventory reports the latest applied production migration as `20261009215750` (`passkey_ip_rate_limit`). The October 11–13 hardening migrations in the open PRs are **not applied** to production. No production migration, secret, or customer-data write was performed in this closeout pass.
- Read-only inspection of live SECURITY DEFINER functions confirmed the production `get_signature_request_by_token(text)` and `record_signature(text,text,inet,text)` RPCs are not executable by `anon`; `mark_signature_viewed` and `decline_signature` are still on the older expiry/state logic; `get_exchange_rate` still returns 1 when no effective rate exists; and `get_enabled_sso_providers(text)` executes an aggregate SELECT without a destination/RETURN on the valid-slug path. Source PRs #458, #461 and #471 address these gaps but are not deployed.
- GitHub Actions currently reports selected CI/security/schema/UX jobs as failed with no executed steps and `logs_url: null`; those runs are infrastructure/allocation failures, not evidence that code tests passed or that the code itself failed.
- A local clone attempt failed before checkout because this execution environment could not resolve `github.com`. Therefore no local typecheck, unit suite, SQL migration replay, build, browser E2E or source audit is claimed as executed in this pass.

### New source fixes awaiting verification

| PR | Confirmed issue | Source change | Evidence state |
|---|---|---|---|
| #458 | Public signer cannot load/sign anonymously because lookup and record RPC grants are revoked; expiry/state guards are incomplete | Restore intended bearer-token lookup + record grants; hide draft/expired/voided documents; guard terminal UI states; randomized DB fixtures | Draft / NOT RUN |
| #469 | Login accepted only `/app/*`, discarding selected `/upgrade?plan=…`; OAuth/MFA and first-time onboarding could lose the choice too | Safe allowlist, expiring one-time same-tab return, MFA-aware callback, onboarding return, idempotent navigation | Draft / NOT RUN |
| #470 | Duplicate daily attendance rows could make `.maybeSingle()` throw before open-session lookup; failed refreshes could leave stale clock actions enabled | Bound daily summary query; keep open-session query date-independent; pause actions and offer retry on unknown state | Draft / NOT RUN |
| #471 | Public SSO lookup returned JSONB but had no `INTO`/RETURN for the valid-slug aggregate | Forward migration, enabled-only public fields, explicit grants/search path, DB regression, local-gate integration and source audit | Draft / NOT RUN |
| #472 | Unsupported plan URL displayed Starter fallback but submitted the unsupported plan code | Reject unknown explicit plan codes and return users to the canonical plan list; pricing constitution gate added | Draft / NOT RUN |
| #474 | Discovery and infrastructure CI gates still required disabled Vercel rewrites/security headers even though Cloudflare Worker/Wrangler are authoritative | Validate canonical sitemap/robots, Cloudflare host/static routes/SPA fallback, Worker headers/HTTPS/cache and Wrangler domains | Draft / NOT RUN |
| #461 | Currency conversion could use expired rates and continue showing stale rates after load/tenant-context failures | Effective-window predicate, null-safe RPC callers, explicit retry/error state and regression tests | Draft / NOT RUN |

### Required execution order

1. **Restore a zero-cost verification path**: use the actual `fabric` checkout or an available self-hosted runner; confirm repo root and commit before executing anything. Do not run against an uncertain directory.
2. Run `bash -n scripts/verify-local-ci.sh`, `bash scripts/verify-local-ci.sh --pre-payment`, `npm run security:all`, `npm run test:unit`, typecheck, and `npm run build` against an integrated branch. Capture raw output and commit SHA.
3. Review and merge the code-only PRs only after their tests pass. Then apply the migrations in timestamp order through the authorized deployment path and verify the live function grants/definitions plus DB regressions. Do not manually mutate production to imitate migration state.
4. Promote the verified current main through the manual Cloudflare release path using owner-authorized credentials; verify `avenize.com`, `app.avenize.com`, robots/sitemap and Google OAuth/PKCE, then run authenticated browser journeys.
5. **Payment proof remains last**: only after codebase/security/deployment gates pass, run the controlled checkout → provider verification/webhook → ledger → entitlement → attribution journey. No real payment was initiated in this pass.
6. Keep iOS/Android deferred unless a concrete web launch blocker proves otherwise.

### Current terminal states

- Code changes in this pass: **implemented on isolated branches / PRs**.
- Automated execution for those new changes: **NOT RUN**.
- Production migration application and live deployment: **BLOCKED / owner-authorized release path required**.
- Google OAuth live verification: **BLOCKED until current main is promoted**.
- Payment lifecycle/attribution proof: **BLOCKED and deliberately last**.
- Ads readiness: **NO-GO until the required evidence above exists**.

Status: active
Updated: 2026-10-03
Cost policy: no paid dependency required for this closeout.

This is the execution board for the remaining acquisition blockers. A source implementation is not treated as closed until the required external evidence exists.

## Closure sequence

| ID | Gate | Owner/specialist | Evidence required | Existing command / surface | State |
|---|---|---|---|---|---|
| P0 | Cloudflare authoritative deployment | Release Verification + Infrastructure | Successful current-main build/deploy and live response | `npm run deploy:cloudflare`, `npm run verify:cloudflare-live` | BLOCKED / external |
| P1 | Production browser funnel | Evidence QA + UX Architect | Marketing → signup → login → onboarding → app browser evidence | `npm run test:production:auth`, browser verification | BLOCKED / external |
| P2 | Payment lifecycle | Revenue + Backend/Data + Evidence QA | Controlled purchase → provider verification → webhook → ledger → entitlement → attribution | `npm run test:production:payment` | BLOCKED / external |
| P3 | Ads source gate | Reality Checker | Source gate output with no unexpected failures | `npm run avenize:ads-readiness` | BLOCKED until P0–P2 and CI evidence |
| P4 | CI certification | Release Verification | Successful executable GitHub Actions jobs and artifacts | acquisition-readiness workflow | BLOCKED / runner evidence |
| P5 | Native release | Mobile + Evidence QA | Signed Android/iOS artifacts + real-device critical-path evidence | mobile signed-release workflow + store readiness gate | BLOCKED / external |
| P6 | Security configuration | Security Engineer | Current production security evidence; unresolved provider warnings explicitly documented | `npm run security:all` + Supabase security review | PARTIAL / configuration |
| P7 | Revenue instrumentation | Analytics/Revenue | Signup attribution → checkout → paid → entitlement → revenue attribution proof | production telemetry/payment proof | BLOCKED / external |

## Execution rule

Do not solve an external blocker by weakening a source gate. If a provider, runner, production host or device is unavailable, keep the blocker explicit and preserve the fail-closed state.

## Evidence package

For every closed gate record:
- commit SHA tested;
- environment;
- timestamp;
- command/action performed;
- raw result or artifact reference;
- relevant URL/path;
- expected result;
- observed result;
- reviewer/specialist;
- remaining limitation.

## Specialist handoffs

### Release Verification
Prove the authoritative Cloudflare release path and record deployment/build evidence.

### Evidence QA
Prove the browser funnel, including responsive and accessibility-critical states. Do not infer live behavior from source code.

### Revenue Specialist
Prove the complete payment lifecycle and attribution chain. A successful provider checkout alone is insufficient.

### Security Engineer
Review remaining configuration warnings and distinguish application compensating controls from provider-native controls.

### Reality Checker
Reject closure when a claim lacks the evidence demanded by the gate.

## Definition of ads-ready

Avenize can enter paid acquisition only when the required external gates are evidenced. Source-level readiness, a passing unit suite, or a green repository-only contract does not substitute for live deployment, live browser, payment, CI, or device evidence.
