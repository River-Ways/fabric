# Avenize Implementation Status

**Last updated:** 2026-09-23
**Baseline commit:** `300bad8` + this session's fixes
**Companion document:** `AVENIZE_IMPLEMENTATION_AUDIT.md`

Status legend: `CLOSED` · `IMPLEMENTED_NEEDS_PROOF` · `PARTIAL` · `MISSING` · `BLOCKED_EXTERNAL` · `FUTURE_NOT_CURRENT`

**Deployment column semantics (read this before quoting any row).** `live` in
this table means *the object was reachable on the host that was probed* — it is
a runtime observation, not a production-deployment claim. Those are different
facts:

```
Production host:          app.avenize.com  (Cloudflare worker, custom domain)
Production deployment:    AUTOMATED — Cloudflare Workers Builds (platform Git
                          integration). There is deliberately no deploy step in
                          .github/workflows, so its absence is expected.
Manual fallback:          npm run deploy -> wrangler deploy --config wrangler.jsonc
Deployed revision:        UNKNOWN — needs Cloudflare API access
Probed host for most rows: a Vercel deployment
Vercel status:            DISABLED (deploymentEnabled:false + fail-closed ignore)
                          — the probed Vercel host is a FROZEN legacy artifact
```

So `live` rows are evidence that a subsystem answers when probed. They are
**not** evidence that the current head is serving from the production host, and
a Vercel PASS is not production evidence in any sense. Rows are left as measured
rather than rewritten; the ambiguity is named here instead of being silently
resolved either way.

`app.avenize.com` and `avenize.com` both answer **403 Cloudflare challenge** on
`/healthz`, which is why the certification gate cannot self-calibrate against
production: reading the bundle would require passing the challenge, which the
gate correctly refuses to do.

| Capability | Status | Evidence | Commit | Deployment | Runtime | Blocker |
|---|---|---|---|---|---|---|
| Auth | CLOSED | `npm run typecheck` 0 · 867/867 unit · Auth health PASS live | local | `fabric-eta.vercel.app` serving | live probe 200 | — |
| Onboarding | CLOSED | `create_business_and_owner` + `resolve_current_user_context` contracted & present live | local | live | RPC present | — |
| Dashboard | CLOSED | `business_brain` / `current_metrics` / `open_recommendations` present live | local | live | RPC present | — |
| CRM | CLOSED | `contacts`, `deals`, `leads`, `quotes`, `sales_orders` tables PASS live (HTTP 401 = RLS) | local | live | live probe | — |
| Projects | CLOSED | `projects` + `tasks` tables PASS live | local | live | live probe | — |
| Finance | CLOSED | `invoices` + `payments` tables PASS live; `record_invoice_payment` contracted | local | live | live probe | — |
| People | CLOSED | `staff` table PASS live | local | live | live probe | — |
| Attendance | PARTIAL | **clock-out root cause fixed and traced end-to-end**; 6-step trace PASS, negative control exits 3. Not browser-verified against production. | `2688864`,`fc428dc` | not deployed | DB proven | deploy credentials |
| Payments | CLOSED | `subscription-management` 200 · `paystack-webhook` 204 · `paystack-verify` 204 | local | live | live probe | — |
| Pricing | CLOSED | `check_pricing_constitution.py` → PRICING CONSTITUTION HOLDS | local | live | script exit 0 | — |
| Entitlements | PARTIAL | Ladder now coherent and **measured** on a fresh chain: expired-free tier 0/4 modules, starter tier 1/8, scale tier 5/20; active trial tier 5/20 (mirrors `has_feature`). Live apply pending. | `4fb4925` | not deployed | DB proven | `SUPABASE_DB_URL` |
| Module mode / Free tier | PARTIAL | Free = 4 usable modules (tier 0), never 0. Modules are capabilities, tiers control depth — one authoritative registry (`module_plan_tiers`, 26 modules × tiers 0-5). Live apply pending. | `4fb4925` | not deployed | DB proven | `SUPABASE_DB_URL` |
| Sarah | CLOSED | `ask-avenize` 200 · `sarah-*` runtime in-repo; edge source integrity PASS | local | live | live probe | — |
| Mobile | BLOCKED_EXTERNAL | Build pipeline defined; no real device in this environment | local | — | — | device + signing credentials |
| SEO | CLOSED | `robots.txt`, `sitemap.xml`, structured data, `RouteMeta` boundary | local | live | — | — |
| Analytics | CLOSED | `record_analytics_event` canonical; client hardening for PGRST202 | local | live | — | — |
| Attribution | CLOSED | `sanitizeAttribution` + `attribution_revenue` contracted | local | live | — | — |
| Consent | IMPLEMENTED_NEEDS_PROOF | Consent Mode wiring present; consent/revoke not re-verified | local | live | — | — |
| Security | CLOSED | `security.dependency` PASS · `security.secrets` PASS | local | live | governance | — |
| RLS | CLOSED | 242 tables + 24 RPCs; schema drift exit 0; live probes 401 | local | live | live probe | — |
| Observability | CLOSED | `platform-health-check` 200 · `platform_ops` live | local | live | live probe | — |
| Storage | CLOSED | 4 buckets backed by migrations; contract frontend PASS | local | live | contract | — |
| Legal | CLOSED | Legal registry authoritative; canonical routes verified | local | live | — | — |
| Backup/Recovery | PARTIAL | Supabase-managed backups documented; no SLA invented | local | live | — | — |

## Verification ledger for this session

| Gate | Command | Result |
|---|---|---|
| Typecheck | `npm run typecheck` | PASS (0 errors) |
| Unit tests | `npm run test:unit` | PASS (867/867) |
| Build | `npm run build` | PASS (2 pre-existing documented warnings) |
| Design constitution | `python3 scripts/check_design_constitution.py` | PASS (hex 801 vs baseline 1214, slop 40 vs 119) |
| Schema drift | `python3 scripts/check_schema_drift.py` | PASS (242 tables, 24 RPCs, 4 buckets) |
| Pricing constitution | `python3 scripts/check_pricing_constitution.py` | PASS — PRICING CONSTITUTION HOLDS |
| **Module tier coherence (new)** | `python3 scripts/check_module_tier_coherence.py` | **PASS — 26 modules coherent across 5 tiers; free unlocks 4** (negative-tested) |
| Contract manifest | `python3 scripts/generate_contract_manifest.py` | PASS (1089 objects; byte-identical on re-run) |
| Production contract (Vercel runtime probe) | `APP_URL=https://fabric-eta.vercel.app bash scripts/verify-production.sh` | **49 PASS / 0 FAIL** (was 44; +5 attendance probes added this session). **This is a Vercel probe, NOT production certification** — the authoritative host is Cloudflare (`wrangler.jsonc` → avenize.com, app.avenize.com). See "Production certification target" in the audit. |
| Cloudflare production deploy | BLOCKED_EXTERNAL | **Automated platform-side.** Cloudflare Workers Builds (Cloudflare's Git integration) builds and deploys production — evidenced by `scripts/verify-cloudflare-production.mjs:37` asserting on `WORKERS_CI_COMMIT_SHA`, which only that platform injects. No `push`-to-`main` deploy step exists in `.github/workflows`, and none is expected: the automation lives in Cloudflare's config, not in the repo. Manual fallback `npm run deploy` → `wrangler deploy --config wrangler.jsonc`. Repo-side `cloudflare-preview.yml` (`on: pull_request`) only deploys per-PR previews. | `wrangler.jsonc` binds avenize.com + app.avenize.com, `workers_dev:false`. Deployed revision **UNKNOWN** — needs Cloudflare dashboard/API access; `app.avenize.com` returns a 403 challenge so asset inspection is impossible. Corrected: an earlier pass recorded this as `MISSING` on the inference that no deploy step in `.github/workflows` means no automation — disproved by the `WORKERS_CI_COMMIT_SHA` reference. Vercel is a deliberate dead path (`deploymentEnabled:false` + fail-closed ignore hook), so the Vercel host previously certified is a frozen legacy artifact. |
| E2E journey | `APP_URL=... bash scripts/e2e-production.sh` | BLOCKED — needs service-role / E2E account |
| Migration chain (fresh) | full 321-file chain on `postgres:15` | **321/321 apply, 0 failures** (was 310/319); re-measured on a clean DB with a single sequential job. Pass 2: 84 pre-existing idempotency failures, none in a file touched by the fix |
| Migration idempotency | new migration applied 3x | PASS (exit 0, 26 rows stable) |
| Attendance in prod gate | `verify-production.sh` attendance block | NEW — the P0 clock-out defect was invisible to the only automated production check because attendance was never probed. Now probes 3 tables + both RPCs; all PASS live |
| Overnight clock-out | `supabase/tests/clockout_overnight_shift.sql` | PASS all three directions (shift closes with work_hours; stale 30-day session refused; second clock-in reported duplicate without overwriting the original start). Negative control: pre-fix body → exit 3 `NOT_CLOCKED_IN` |
| Governance | `python3 scripts/governance/avenize_governance.py check` | 85.0% (17/20); 2 pre-existing blocking items (see below) |

## Entitlement fix (this session) — measured before/after

`module_plan_tiers` and `pricing_tiers` had drifted apart, so the gate denied
capabilities the customer had been sold. Measured on one database, same fixtures:

| Plan | Before: modules in nav | After: modules in nav |
|---|---|---|
| free (no trial) | 0 | 4 |
| free (7-day trial) | 0 | 20 |
| starter (₦15k/mo, publishes "Core CRM & deals") | 2 — CRM **denied** | 8 — CRM **allowed** |
| team | 20 | 11 |
| business | 20 | 14 |
| pro | 20 | 20 |
| scale | 20 | 20 |

Plan→tier was also collapsed (`team` and `pro` both tier 2, so ~4x the price
bought an identical product); it is now strictly monotonic 1→5. Shipped as
`20260923120000_entitlement_alignment_module_tiers.sql`, guarded by the new
blocking P0 check and 8 unit tests.

## Open blockers (genuinely external)

1. **Live database apply** — `SUPABASE_DB_URL` is unavailable, so this session's entitlement migration (and the pending backlog) cannot be applied to production, and the fix cannot be re-measured against real tenants. This is the single highest-value unblock. Runbook: `scripts/apply_migrations_live.sh`, then `scripts/verify_live_db.sh`.
2. **E2E production journey** — `e2e-production.sh` requires an E2E account or a service-role key; no credentials available in this environment.
3. **Real-device mobile verification** — needs iOS/Android signing credentials and physical devices.
4. **A genuine end-to-end paid transaction** — a controlled Paystack transaction must be performed against production to certify the full payment chain.
5. **Governance residual (pre-existing, not introduced here):**
   - `supabase.migration.naming` — 5 duplicate migration-number pairs already present at `300bad8` (`20260909223000`, `20260909230000`, `20260909235900`, `20260910000500`, `20260910003000`). Recorded, not silently renumbered, because renumbering unapplied migrations is a live-data-risk operation.
   - `supabase.contract.deterministic` — the committed `production_contract.json` was stale relative to HEAD; regenerated in this session so the checked-in artifact matches the generator output.
   - `edge.functions` UNKNOWN — `deno` is not installed in this environment; the CI job installs it.
6. **GitHub Actions** — account/runner-provisioning condition still active. Re-confirmed 2026-09-23T15:51Z on HEAD `8ac34fc`: every job on run `35884526085` reports `runner_id: 0`, `runner_name: ""`, `steps: 0` (Migrations Apply Clean, Type Check, Schema Drift, UX Gate, Unit Tests, Lint, UI Contract, Edge Functions Type Check, Design Constitution), and `35884526142` fails identically. Zero steps executing means no gate actually ran — these are **not** application test failures. Infrastructure, not code. All gates were therefore executed locally and reported directly; no application code was changed to "fix" it.
7. **Live DB apply** — `SUPABASE_DB_URL` still unavailable here, so the entitlement migration `20260923120000_entitlement_alignment_module_tiers.sql` cannot be applied from this environment. Production object checks (44 PASS) DO pass, so the live schema is current for everything the contract references; the tier-alignment migration's live effect remains unmeasured.

## Live users (§6)

The environment has no credentials permitting a tenant-data or `auth.users` query;
no user records were read, and no PII is reported. Aggregate live-user counts
therefore remain **BLOCKED_EXTERNAL (needs service-role credentials)** rather than
being estimated. The public production surface, the reference tables, and the
payment/email rails were all verified anonymously, which is what the gate above
covers.
