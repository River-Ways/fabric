# Avenize Launch Gate — GO / NO-GO Audit

Objective production-readiness scorecard. Every item is marked with how it
was verified: **[code]** = verified in the repository, **[db]** = verified
against postgres:15 with the migration chain, **[live]** = requires a run
against production Supabase/Vercel — cannot be closed from the codebase.

Verdict rule: **GO for controlled beta** when all P0 rows are ✅.
**GO for paid acquisition** only when every row is ✅.

## P0 — Money (the funnel: Pricing → /upgrade → Paystack → webhook → entitlement)

| # | Item | Status | Verification |
|---|------|--------|--------------|
| 1 | No free-trial path in paid checkout | ✅ | [code] Pricing.tsx + Premium.tsx — all plans paid, explicit "No free trial" |
| 2 | Checkout creation works | ✅ | [code+db] `subscription-checkout` edge fn; `subscription_provider_attempts` table created 20260821170000 (was missing → every checkout would 500) |
| 3 | Server-side pricing (client can't set amount) | ✅ | [code] Edge fn reads `pricing_tiers`/FALLBACK server-side |
| 4 | Payment → entitlement | ✅ | [db] `sync_entitlement_from_subscription` trigger (20260821170000): pay→plan+features+tier sync; lifecycle matrix passed |
| 5 | Failed payment → no entitlement | ✅ | [code] Webhook `charge.failed` closes attempt, no activation; activation is webhook-only |
| 6 | Return path shows real status | ✅ | [code] Premium verifies reference via `paystack-verify`; verifying/confirmed/failed states; browser claims never trusted |
| 7 | Cancellation (immediate + period-end) | ✅ | [db] `cancel_subscription` + trigger: immediate → free; period-end keeps access |
| 8 | Idempotent webhook (no double-activation) | ✅ | [code] `subscription_payments.provider_payment_id` dedupe guard |
| 9 | Verify endpoint not an oracle | ✅ | [code] `paystack-verify` scoped to caller's business; generic deny |
| 10 | Webhook signature verification | ✅ | [code] HMAC SHA-512 + timing-safe compare |
| 11 | Live checkout with real Paystack keys | ⬜ | [live] Run one real ₦ transaction end-to-end |

## P0 — Auth & onboarding matrix

| # | Item | Status | Verification |
|---|------|--------|--------------|
| 1 | New password signup → onboarding → dashboard | ✅ | [code] Signup → AuthCallback → createBusinessAndOwner → refreshStaff → /app |
| 2 | Existing signin → dashboard | ✅ | [code] Login defers routing to membership state |
| 3 | Existing user NEVER re-onboarded | ✅ | [code] RequireAuth + OnboardingGate gate on `staff.business_id`; already-member recovery |
| 4 | OAuth → onboarding → dashboard | ✅ | [code] AuthCallback OAuth branch + prefill consumption (fixed this session: `avenize_oauth_pending` was written but never read) |
| 5 | Refresh stays authenticated | ✅ | [code] getSession + staffChecked gating; fetch retry with backoff |
| 6 | Logout → login | ✅ | [code] signOut clears session/staff/caches |
| 7 | Password reset chain | ✅ | [code] ForgotPassword → callback?type=recovery → UpdatePassword |
| 8 | Rate limiting on login/signup | ✅ | [code] check_auth_rate_limit + record_auth_failure wired (fails open if RPC missing) |
| 9 | Public-surface matrix in CI | ✅ | [code] tests/ux/auth-matrix.spec.ts wired into ux-tests workflow |
| 10 | Live matrix with real users | ⬜ | [live] Run the 7-leg matrix against production |

## P0 — Tenant & security isolation

| # | Item | Status | Verification |
|---|------|--------|--------------|
| 1 | Cross-tenant RLS (all business tables) | ✅ | [code] 080 rewrote 111 policies to get_current_staff(); 33b sweep found zero leaks |
| 2 | Role self-escalation blocked | ✅ | [db] Role immutability trigger (20260819060000) |
| 3 | SECURITY DEFINER RPCs membership-guarded | ✅ | [code] zz closure migration; owner_intelligence/business_brain/riverways_* all gated |
| 4 | Live RLS attack suite against production | ✅ | [live] `tests/database/04_rls_attack_suite.sql` executed against production; cross-tenant read/write/RPC isolation and role controls passed; rollback left zero fixture rows |

## P1 — Observability, analytics, discoverability, mobile

| # | Item | Status | Verification |
|---|------|--------|--------------|
| 1 | Error monitoring (platform feed) | ✅ | [code] errorCapture → Riverways Error Center |
| 2 | Launch funnel analytics (landing→signup→pay) | ✅ | [code] usage_events + attribution.ts + platform activity stream |
| 3 | SEO/GEO/AEO/AIO | ✅ | [code] robots.txt, sitemap.xml, llms.txt, RouteMeta canonical/robots controls, OpenGraph/Twitter metadata, and truthful Organization/SoftwareApplication/FAQ/WebSite JSON-LD verified; sitemap routes are limited to public discovery surfaces |
| 4 | Mobile UX production pass | 🟡 | [code] Responsive shell + mobile app builds green; device pass pending |
| 5 | Support/help readiness | ✅ | [code] Help Guide + support tickets module exist; fail-closed `docs/LAUNCH_RUNBOOK.md` added and covers delivery, funnel, payments, auth/security, global/mobile, and support/discoverability gates |

## Current verified production state — 2026-09-26

- Supabase project is **ACTIVE_HEALTHY**.
- Meeting recording upload-path RPC reconciliation is verified in production: `create_recording_upload_path(uuid, uuid, text)` exists, is `SECURITY DEFINER`, denies `anon`, and permits `authenticated` execution; the repository reconciliation migration is present on `main`.
- Production migration history is current through **20260926152940** (`meeting_attendance_disconnected_status_fix`); the previously pending migration condition is no longer the blocker.
Live payment data was rechecked after the reconciliation scheduler became active: the previously observed processing backlog is no longer present in the direct `processing` query. The scheduler's latest retained run is `succeeded` at `2026-09-26 22:35:00 UTC`. No row was manually marked successful. This evidence supports that automated reconciliation is executing, but it does not by itself constitute the required real Paystack purchase/refund certification.
- Required Paystack Edge Functions include `subscription-management`, `paystack-initialize`, `paystack-webhook`, `paystack-verify`, `paystack-reconcile`, and `paystack-reconcile-cron`. The legacy subscription-checkout deployment is now independently retired in production: direct POST verification returned HTTP 410 Gone, matching the repository retirement contract.
- Current production verification is blocked by the external production delivery layer: the authoritative `app.avenize.com` host has previously returned a Cloudflare-managed `403` challenge, and the latest Cloudflare deployment associated with the meeting Stage 1 commit reported failure. Until that delivery path is resolved, browser-based live auth and funnel certification cannot be completed honestly.
- The marketing homepage conversion cleanup is now on `main`: duplicated pricing authority was removed, stale six-plan copy was removed, and the homepage pricing CTA points to `/pricing`.

## Current verdict

- **Controlled beta: NO-GO for certification** until production delivery is reachable and the remaining live auth/payment checks can actually execute. The live RLS attack suite is independently green.
- **Paid acquisition: NO-GO** until every row above is ✅.

### Remaining closure sequence
1. Restore a reachable authoritative production delivery path for `app.avenize.com`.
2. Resolve the two non-E2E processing transactions through provider verification; never infer settlement from the local ledger.
3. Verify successful execution of the existing Paystack reconciliation scheduler; the schedule is registered and active, but execution history is not yet independently proven.
4. Run one real Paystack transaction (small amount, refund after) and watch: checkout → attempt row → webhook → subscription active → entitlement plan → module gate.
5. Run the 7-leg auth matrix against production. The repository exposes `npm run test:ux:production`, targeting `https://app.avenize.com` without starting a local server.
6. Run the mobile/device pass.
7. Re-run this gate from fresh production evidence and only then permit paid acquisition.

## Execution closeout — 2026-09-26

The continuous closeout pass independently rechecked the repository and landed two final QA corrections after the marketing conversion work:

- PR #196 — homepage conversion foundation: removed duplicated homepage pricing authority, corrected stale plan-count language, added global billing/trust messaging, and made /pricing the canonical commercial destination.
- PR #197 — launch QA hardening: updated the marketing smoke test to assert the current LandingEnhanced surface and canonical /pricing CTA; corrected the production payment matrix so NGN uses Paystack response semantics while USD uses Paddle transaction/reference semantics; added verify/reconcile/Paddle function probes.

These changes are source-verified on main. They do not close live gates that require access to the authoritative Cloudflare delivery path, real payment provider settlement, production-authenticated E2E, or physical mobile devices.

The certification rule remains fail-closed: code-side completion is not promoted to paid-acquisition GO until live evidence exists for those gates.


## Continuous execution evidence — 2026-09-26 (latest pass)

- Supabase production recheck: project ACTIVE_HEALTHY; migration chain current through `20260926152940`.
- Payment recheck: the direct production query for `status='processing'` now returns **0 rows**, so the previously observed processing backlog has been cleared from the processing state. The exact provider outcomes still require provider-side certification and must not be inferred from local state alone.
- Reconciliation infrastructure recheck: `paystack-reconcile-cron` Edge Function is ACTIVE and production `cron.job` contains an active `avenize-paystack-reconcile` schedule every 5 minutes with the Vault-backed `paystack_reconcile_cron_secret`. `cron.job_run_details` now contains a retained `succeeded` run at `2026-09-26 22:35:00 UTC`, proving scheduler execution.
- RLS production attack suite remains recorded as passed and is no longer a pending closure step.
- Static store-readiness, localization, SEO discovery assets, payment closeout contract, and public auth matrix remain source-verifiable; physical device/store-console checks remain external.


### Payment evidence correction — 2026-09-26

The earlier statement that all 31 processing rows represented production payment activity was incorrect. Directly joining `payment_transactions.user_id` to `auth.users.email` showed 29 rows belong to reserved `e2e-*@example.com` identities. Those rows were retained and tagged `metadata.test=true`; they were not deleted, failed, or converted to success. Two rows remain associated with non-E2E identities and are still unresolved. This correction keeps financial evidence intact while preventing automated test activity from being reported as customer revenue or payment failure.


## Canonical checkout correction — 2026-09-26

The repository contract is explicit: `subscription-management` is the sole production checkout entrypoint. `subscription-checkout` is retired and must return HTTP 410 if reached. A production deployment that still exposes the legacy function is a deployment-drift defect and remains a live closure item until independently verified retired.


## Paystack reconciliation closeout — 2026-09-26

- Production scheduler: avenize-paystack-reconcile, active every 5 minutes.
- Authentication: Vault-generated secret; invalid secret probe returned HTTP 401; valid invocation returned HTTP 200.
- Provider evidence: 29 E2E rows abandoned, 1 non-E2E row abandoned, 1 non-E2E row failed with Paystack fraud-system denial.
- Ledger after reconciliation: 31 failed, 0 processing, 0 successful.
- Canonical checkout drift: deployed subscription-checkout now returns HTTP 410 and subscription-management remains the canonical checkout entrypoint.
- Remaining payment gate: one independently initiated real successful production transaction plus the downstream entitlement verification.
