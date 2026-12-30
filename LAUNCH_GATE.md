> **Deployment-policy update — 30 December 2026:** Vercel is the selected application hosting target. The default `npm run deploy` command creates a Vercel Preview; automatic Git deployment from `main` remains disabled; Production promotion requires the guarded manual script, explicit approval and independent evidence. The existing Cloudflare Worker remains the current production-serving path and rollback option until that cutover is independently verified and explicitly approved. Older references in this historical closeout record that call Cloudflare the authoritative long-term deployment target are historical and superseded by this policy; they remain evidence of the earlier architecture, not current target selection.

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
| 2 | Checkout creation works | ✅ | [code+db] `subscription-management` is the canonical checkout function; `subscription-checkout` is retired and deployed as HTTP 410; `subscription_provider_attempts` table exists |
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
| 8 | Auth abuse throttling | ⚠️ | Client-writable email lockout RPCs revoked after adversarial review found lockout-poisoning. Supabase Auth native throttling must be verified in project settings; trusted server/IP throttling + CAPTCHA for custom passkey flows remain follow-up controls. |
| 9 | Public-surface matrix in CI | ✅ | [code] tests/ux/auth-matrix.spec.ts wired into ux-tests workflow |
| 10 | Live matrix with real users | ⬜ | [live] Run the 7-leg matrix against production |

## P0 — Tenant & security isolation

| # | Item | Status | Verification |
|---|------|--------|--------------|
| 1 | Cross-tenant RLS (all business tables) | ✅ | [code] 080 rewrote 111 policies to get_current_staff(); 33b sweep found zero leaks |
| 2 | Staff role/tenant self-escalation | BLOCKED | [live] staff_self_update permits self-updates to role and business_id; no protective trigger exists in production and migration 20260819060000 is absent from the live ledger. A stronger forward-only guard and adversarial tests are being added; production remains unremediated. |
| 3 | SECURITY DEFINER RPCs membership-guarded | ✅ | [code] zz closure migration; owner_intelligence/business_brain/riverways_* all gated |
| 4 | Live RLS attack suite against production | ✅ | [live] `tests/database/04_rls_attack_suite.sql` executed against production; cross-tenant read/write/RPC isolation and role controls passed; rollback left zero fixture rows |

## P1 — Observability, analytics, discoverability, mobile

| # | Item | Status | Verification |
|---|------|--------|--------------|
| 1 | Error monitoring (platform feed) | ✅ | [code] errorCapture → Riverways Error Center |
| 2 | Launch funnel analytics (landing→signup→pay) | ✅ | [code] usage_events + attribution.ts + platform activity stream |
| 3 | SEO/GEO/AEO/AIO | ✅ | [code] robots.txt, sitemap.xml, llms.txt, RouteMeta canonical/robots controls, OpenGraph/Twitter metadata, and truthful Organization/SoftwareApplication/FAQ/WebSite JSON-LD verified; sitemap routes are limited to public discovery surfaces |
| 4 | Mobile UX production pass | ⏸️ | Explicitly deferred after 2026-10-05 launch-closeout decision; return after web production closeout |
| 5 | Support/help readiness | ✅ | [code] Help Guide + support tickets module exist; fail-closed `docs/LAUNCH_RUNBOOK.md` added and covers delivery, funnel, payments, auth/security, global/mobile, and support/discoverability gates |

## Current verified production state — 2026-09-26

- Supabase project is **ACTIVE_HEALTHY**.
- Meeting recording upload-path RPC reconciliation is verified in production: `create_recording_upload_path(uuid, uuid, text)` exists, is `SECURITY DEFINER`, denies `anon`, and permits `authenticated` execution; the repository reconciliation migration is present on `main`.
- Production migration history is current through **20260926152940** (`meeting_attendance_disconnected_status_fix`); the previously pending migration condition is no longer the blocker.
Live payment data was rechecked after the reconciliation scheduler became active: the previously observed processing backlog is no longer present in the direct `processing` query. The scheduler's latest retained run is `succeeded` at `2026-09-26 22:35:00 UTC`. No row was manually marked successful. This evidence supports that automated reconciliation is executing, but it does not by itself constitute the required real Paystack purchase/refund certification.
- Required Paystack Edge Functions include `subscription-management`, `paystack-initialize`, `paystack-webhook`, `paystack-verify`, `paystack-reconcile`, and `paystack-reconcile-cron`. The legacy `subscription-checkout` deployment is independently reconciled in production: deployed version 13 contains the self-contained HTTP 410 retirement runtime, with no checkout logic or dependency on shared runtime imports.
- Current production verification is blocked by the external production delivery layer: the authoritative `app.avenize.com` host has previously returned a Cloudflare-managed `403` challenge, and the latest Cloudflare deployment associated with the meeting Stage 1 commit reported failure. Until that delivery path is resolved, browser-based live auth and funnel certification cannot be completed honestly.
- The marketing homepage conversion cleanup is now on `main`: duplicated pricing authority was removed, stale six-plan copy was removed, and the homepage pricing CTA points to `/pricing`.

## Current verdict

- **Controlled beta: NO-GO for certification** until production delivery is reachable and the remaining live auth/payment checks can actually execute. Existing cross-tenant checks have run, but staff role/tenant self-escalation remains a P0 blocker; do not treat the suite as complete certification.
- **Paid acquisition: NO-GO** until every row above is ✅.

### Remaining closure sequence
1. Restore a reachable authoritative production delivery path for `app.avenize.com`.
2. Run one real Paystack transaction (small amount, refund after) and watch: checkout → attempt row → webhook → subscription active → entitlement plan → module gate.
3. Run the 7-leg auth matrix against production. The repository exposes `npm run test:ux:production`, targeting `https://app.avenize.com` without starting a local server.
4. **Deferred:** Android/iOS device and store acceptance; return after web production closeout.
5. Re-run this gate from fresh production evidence and only then permit paid acquisition.

## Execution closeout — 2026-09-26

The continuous closeout pass independently rechecked the repository and landed two final QA corrections after the marketing conversion work:

- PR #196 — homepage conversion foundation: removed duplicated homepage pricing authority, corrected stale plan-count language, added global billing/trust messaging, and made /pricing the canonical commercial destination.
- PR #197 — launch QA hardening: updated the marketing smoke test to assert the current LandingCanonical surface and canonical /pricing CTA; corrected the production payment matrix so NGN uses Paystack response semantics while USD uses Paddle transaction/reference semantics; added verify/reconcile/Paddle function probes.

These changes are source-verified on main. They do not close live gates that require access to the authoritative Cloudflare delivery path, real payment provider settlement, production-authenticated E2E, or physical mobile devices.

The certification rule remains fail-closed: code-side completion is not promoted to paid-acquisition GO until live evidence exists for those gates.


## Continuous execution evidence — 2026-09-26 (latest pass)

- Supabase production recheck: project ACTIVE_HEALTHY; migration chain current through `20260926152940`.
- Payment recheck: the direct production query for `status='processing'` now returns **0 rows**, so the previously observed processing backlog has been cleared from the processing state. The exact provider outcomes still require provider-side certification and must not be inferred from local state alone.
- Reconciliation infrastructure recheck: `paystack-reconcile-cron` Edge Function is ACTIVE and production `cron.job` contains an active `avenize-paystack-reconcile` schedule every 5 minutes with the Vault-backed `paystack_reconcile_cron_secret`. `cron.job_run_details` now contains a retained `succeeded` run at `2026-09-26 22:35:00 UTC`, proving scheduler execution.
- RLS production attack suite remains recorded as passed and is no longer a pending closure step.
- Static store-readiness, localization, SEO discovery assets, payment closeout contract, and public auth matrix remain source-verifiable; physical device/store-console checks remain external.


### Payment evidence correction — 2026-09-26

The earlier statement that all 31 processing rows represented production payment activity was incorrect. Directly joining `payment_transactions.user_id` to `auth.users.email` showed 29 rows belong to reserved `e2e-*@example.com` identities. Those rows were retained and tagged `metadata.test=true`. Reconciliation subsequently resolved all 31 rows to `failed`: 29 E2E rows were provider-abandoned, one non-E2E row was provider-abandoned, and one non-E2E row failed with a Paystack fraud-system denial. No row was manually promoted to success.


## Canonical checkout correction — 2026-09-26

The repository contract is explicit: `subscription-management` is the sole production checkout entrypoint. The legacy `subscription-checkout` deployment was reconciled directly in production on 2026-09-26: deployed version 13 is the self-contained retirement runtime and the deployment metadata matches the repository retirement contract. It must remain HTTP 410 if reached and must not be used as a checkout path.


## Paystack reconciliation closeout — 2026-09-26

- Production scheduler: avenize-paystack-reconcile, active every 5 minutes.
- Authentication: Vault-generated secret; invalid secret probe returned HTTP 401; valid invocation returned HTTP 200.
- Provider evidence: 29 E2E rows abandoned, 1 non-E2E row abandoned, 1 non-E2E row failed with Paystack fraud-system denial.
- Ledger after reconciliation: 31 failed, 0 processing, 0 successful.
- Canonical checkout drift: deployed subscription-checkout now returns HTTP 410 and subscription-management remains the canonical checkout entrypoint.
- Remaining payment gate: one independently initiated real successful production transaction plus the downstream entitlement verification.


## Continuous closeout evidence — 2026-09-27

### Stages 2–3 production implementation
- Stage 2 parent-integrity and operating-structure read migrations were applied to production: cross-organization parent links and self-parenting are rejected; authenticated members can execute the operating-structure read contract; anonymous execution is denied.
- Production structure remains 38 businesses / 38 legal entities / 38 operating units.
- Stage 3 money foundation migration 20260927012000_global_money_tax_currency_foundation_v1 is applied to production, followed by 20260927012100_global_money_tax_currency_security_v1.
- Production now has 46 active currency reference records, 38 legal-entity-scoped tax rules migrated from the existing tax configuration, and global legal-entity/operating-unit dimensions on accounts, journal entries, journal lines, invoices and payments.
- The production exchange_rates table had drifted to an id/created_at shell; the Stage 3 migration restored its canonical rate/effective-date fields without inventing current FX rates. Missing FX is now represented as unavailable by the new strict conversion RPC rather than silently converting at 1:1.
- Money/tax strict RPCs are not executable by anon; the new conversion RPCs have fixed search paths and no current function_search_path_mutable advisor finding.

### What remains external to code closure
The fail-closed launch gate remains unchanged for the two deliberately deferred items: Cloudflare challenge UX tuning and real-customer Paystack success/refund certification. Production-authenticated browser E2E and physical-device verification (deferred) also remain external evidence gates; they must not be marked green from source inspection alone.

## Continuous closeout evidence — 2026-09-29

- Repository main now contains the auth rate-limit parameter hardening migration (20260929090000_auth_rate_limit_parameter_hardening.sql), merged via PR #276 as commit a69e35a9b279ea0a27170f215807f29aa85f675e. The production database independently reports the hardened check_auth_rate_limit definition with search_path=public, pg_temp; adversarial extreme-parameter and blank-identifier probes were executed successfully.
- Production payment ledger recheck: payment_transactions has 0 processing, 0 successful, 31 failed rows. No successful production payment or entitlement exists yet, so the required real Paystack success/refund certification remains open.
- Production subscription/entitlement recheck: 0 active business subscriptions and 0 non-free entitlements; subscription_provider_attempts currently has 0 processing, 0 succeeded, 0 failed rows. This is consistent with the absence of a certified real successful purchase; it is not evidence of a successful payment path.
- Production migration history includes the live auth-rate-limit hardening migration (20260929073825) and the subsequent privacy/data-export closeout migrations through 20260929075350.
- Supabase security advisors still report broad pre-existing SECURITY DEFINER/RLS advisory findings. The auth rate-limit function is intentionally callable by anon for pre-auth login/signup checks; this remains a documented public-by-design boundary rather than a new launch blocker.
- DNS independently resolves app.avenize.com and avenize.com through Cloudflare. HTTP/browser delivery certification remains external because the connected verification environment cannot independently clear the previously observed Cloudflare challenge boundary.

The paid-acquisition verdict therefore remains fail-closed: the remaining external gates are authoritative Cloudflare production verification, one real successful Paystack transaction followed through entitlement and refund/closure, authenticated production E2E, and physical device verification.

## Continuous closeout evidence — 2026-09-29 (latest independent recheck)

- **Authoritative production HTTP remains externally challenge-shielded.** A fresh connected production fetch of `https://app.avenize.com/login` returned **HTTP 403** with `server: cloudflare`, `cf-mitigated: challenge`, and a current Cloudflare Ray ID. The source gate is correctly failing closed; no application-side bypass was introduced.
- **Supabase production remains healthy.** The project is still ACTIVE_HEALTHY.
- **Payment lifecycle evidence remains empty for successful money movement:** `payment_transactions` = **0 successful / 0 processing / 31 failed**; `business_subscriptions` = **0 active**; `business_entitlements` = **0 non-free**; `subscription_provider_attempts` = **0 processing / 0 succeeded / 0 failed**.
- **Paystack checkout infrastructure is deployed.** Production `subscription-management` is ACTIVE at version 13 and contains server-side Paystack initialization, amount verification, attribution capture, pending/processing ledger writes, and provider verification. Production `paystack-webhook` is ACTIVE at version 25 and performs HMAC verification, provider-side transaction verification, idempotent ledger settlement, subscription creation, and downstream accounting. The database trigger `sync_entitlement_from_subscription` remains attached to `business_subscriptions`.
- **Recurring Paystack mappings are not populated.** Production `paystack_plan_mappings` currently contains **0 rows**. The deployed catalog-sync function only creates/updates USD mappings; recurring provider-plan configuration remains unverified/unpopulated.
- **GitHub Actions evidence is unavailable on the latest main commit.** The commit workflow-run query returned no workflow runs for `8ef77c10f693f079b8b71049547b40def121ea1f`; prior runner-level failures remain unresolved from repository evidence.
- **AppDeploy inventory is empty.** The connected AppDeploy account currently reports no registered apps, so no existing Avenize deployment could be independently verified or promoted through AppDeploy in this session.
- **Paid-acquisition verdict remains fail-closed.** The remaining gates are Cloudflare delivery clearance, one real successful Paystack transaction plus refund/entitlement verification, authenticated production browser E2E, physical device verification, and CI runner restoration.

## Final closure sequence

1. Restore a reachable authoritative production delivery path for `app.avenize.com`.
2. Execute one real Paystack transaction and refund/close it while verifying the complete ledger → subscription → entitlement chain.
3. Run the production authenticated browser matrix.
4. **Deferred:** Complete Android/iOS real-device acceptance after web launch closeout.
5. Restore GitHub Actions runner availability and collect fresh CI evidence.
6. Re-run the launch gate from fresh production evidence; only then permit paid acquisition.

## Continuous execution evidence — 2026-10-03

- Canonical design branch is now promoted to `main`; the retired `LandingEnhanced` implementation is absent and `LandingCanonical` is the active marketing surface.
- The design skill stack is now enforced in CI through `npm run avenize:design:skill-stack`, covering the seven reference lenses, legacy-zero, normalization, browser verification, interaction-state vocabulary, reduced motion, and mobile mark/accessibility checks.
- The native mobile login no longer renders the legacy single-letter `A`; it uses the canonical `AvenizeMark` component with accessibility semantics.
- Typography authority was reconciled: Hanken Grotesk Variable is now the runtime product/brand font; the retired Geist runtime dependency/import was removed, and the brand constitution, design guidance, CSS tokens, package manifest and lockfile were aligned.
- `package-lock.json` was revalidated as valid JSON after the dependency cleanup.
- DNS for `app.avenize.com` resolves through Cloudflare (A: `188.114.97.7`, `188.114.96.7`; AAAA records also present). This proves DNS resolution, not successful application delivery.
- Connected web verification still cannot access `https://app.avenize.com` or `https://avenize.com`; therefore authoritative browser production delivery remains unverified and is not marked green.
- Production payment recheck: `payment_transactions` = 0 processing / 0 successful; `business_subscriptions` = 0 active; non-free entitlements = 0; `paystack_plan_mappings` = 0.
- GitHub Actions has accepted new main-push runs, but the current runs remain queued without executable jobs. CI is therefore not falsely marked green.
- Physical Android/iOS acceptance remains an external evidence gate; the repository-side mobile legacy-mark and accessibility fixes are now implemented.

The fail-closed acquisition rule remains unchanged: code completion is not treated as live production proof. The remaining external evidence gates are authoritative Cloudflare browser delivery, one independently initiated successful Paystack transaction followed through entitlement/refund, authenticated production browser E2E, physical-device acceptance, and executable CI runner evidence.

