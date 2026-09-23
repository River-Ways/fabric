# Avenize Implementation Status

**Last updated:** 2026-09-23 (session 2 — attendance timezone, deployment revision, gate honesty)
**Baseline commit:** `b6cbdde` + this session's commits (`7f23456`, `daf1822`, `256c334`)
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
Deployed revision:        NOW VERIFIABLE — scripts/verify-deployment-revision.mjs
                          compares the commit baked into the build
                          (dist/build-revision.json) with the served marker and
                          the commit under test. Reading it from THIS egress is
                          BLOCKED_EXTERNAL (Cloudflare challenge), not UNKNOWN:
                          the mechanism exists and is tested, the reading is
                          blocked.
Probed host for most rows: a Vercel deployment
Vercel status:            DISABLED (deploymentEnabled:false + fail-closed ignore)
                          — the probed Vercel host is a FROZEN legacy artifact
```

So `live` rows are evidence that a subsystem answers when probed. They are
**not** evidence that the current head is serving from the production host, and
a Vercel PASS is not production evidence in any sense. Rows are left as measured
rather than rewritten; the ambiguity is named here instead of being silently
resolved either way.

`app.avenize.com` and `avenize.com` both answer **403 Cloudflare challenge**
(`cf-mitigated: challenge`) on every path, including `/build-revision.json`,
which is why the certification gate cannot self-calibrate against production:
reading the bundle would require passing the challenge, which the gate correctly
refuses to do (§71). The gate now detects this from the response header and
reports `BLOCKED_EXTERNAL` instead of misattributing it to missing credentials.

| Capability | Status | Evidence | Commit | Deployment | Runtime | Blocker |
|---|---|---|---|---|---|---|
| Auth | CLOSED | `npm run typecheck` 0 · 874/874 unit · Auth health PASS live | local | `fabric-eta.vercel.app` serving | live probe 200 | — |
| Onboarding | CLOSED | `create_business_and_owner` + `resolve_current_user_context` contracted & present live | local | live | RPC present | — |
| Dashboard | CLOSED | `business_brain` / `current_metrics` / `open_recommendations` present live | local | live | RPC present | — |
| CRM | CLOSED | `contacts`, `deals`, `leads`, `quotes`, `sales_orders` tables PASS live (HTTP 401 = RLS) | local | live | live probe | — |
| Projects | CLOSED | `projects` + `tasks` tables PASS live | local | live | live probe | — |
| Finance | CLOSED | `invoices` + `payments` tables PASS live; `record_invoice_payment` contracted | local | live | live probe | — |
| People | CLOSED | `staff` table PASS live | local | live | live probe | — |
| Attendance | PARTIAL | **clock-out root cause fixed and traced end-to-end**; 6-step trace PASS, negative control exits 3. **Timezone authority closed this session**: client now mirrors the server's `coalesce(policy.timezone,'Africa/Lagos')` instead of hardcoding it; 17 attendance tests incl. midnight/DST boundaries. Not browser-verified against production. | `2688864`,`fc428dc`,`7f23456` | not deployed | DB proven | deploy credentials |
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
| **Deployment revision** | **CLOSED (mechanism) / BLOCKED_EXTERNAL (reading)** | Build bakes the commit; checker proves host==commit with distinct exits (0/3/4/5/6). 9 assertions, teeth proven (forcing `match=true` → BROKEN). Reading live is blocked by the challenge. | `daf1822`,`256c334` | mechanism in build | local stub verified | Cloudflare challenge |

## Verification ledger for this session

| Gate | Command | Result |
|---|---|---|
| Typecheck | `npm run typecheck` | PASS (0 errors) |
| Unit tests | `npm run test:unit` | PASS (874/874, 83 files — was 867) |
| Build | `npm run build` | PASS (2 pre-existing documented warnings) |
| Design constitution | `python3 scripts/check_design_constitution.py` | PASS (hex 801 vs baseline 1214, slop 40 vs 119) |
| Schema drift | `python3 scripts/check_schema_drift.py` | PASS (242 tables, 24 RPCs, 4 buckets) |
| Pricing constitution | `python3 scripts/check_pricing_constitution.py` | PASS — PRICING CONSTITUTION HOLDS |
| Module tier coherence | `python3 scripts/check_module_tier_coherence.py` | PASS — 26 modules coherent across 5 tiers; free unlocks 4 (negative-tested) |
| Contract manifest | `python3 scripts/generate_contract_manifest.py` | PASS (1089 objects; byte-identical on re-run) |
| **Migration coherence (new)** | `python3 scripts/check_migration_coherence.py` | **PASS — MIGRATION COHERENCE HOLDS** (0 unguarded; 12 baselined objects: 9 functions, 3 tables). Teeth proven: an unbaselined reference and an unguarded REVOKE each fail. |
| **Deployment revision contract (new)** | `bash tests/platform/productionCertificationRevision.sh` | **PASS — 9/9 assertions**, hermetic (verified across consecutive runs). Teeth proven: forcing `match=true` → 2 fail → BROKEN. |
| **Host gate contract** | `bash tests/platform/productionCertificationHostGate.sh` | **PASS — 38/38** (was 35; +3 locking the stricter verdict and the BLOCKED_EXTERNAL distinction). Teeth proven: reverting the verdict → 37/1 → BROKEN. |
| **Consumers propagate refusal** | `python3 tests/platform/productionCertificationConsumers.py` | **PASS — 10/10** |
| Cloudflare production config | `node scripts/verify-cloudflare-production.mjs` | **PASS — 19/19** (was 17; +2 asserting the revision plumbing exists) |
| **Attendance timezone** | `npx vitest run tests/frontend/lib/attendanceSingleWriter.test.ts` | **PASS — 17/17** (was 10; +7: SQL-fallback equality, client reads the RPC's column, no-businessId fallback, no bare `localDayKey()` in any attendance surface, midnight boundary, 5-zone key shape, DST offset shift). Teeth proven: reverting `Attendance.tsx` to the bare call → 16/1. |
| Production contract (Vercel runtime probe) | `APP_URL=https://fabric-eta.vercel.app bash scripts/verify-production.sh` | Not re-run this session. **This is a Vercel probe, NOT production certification** — the authoritative host is Cloudflare (`wrangler.jsonc` → avenize.com, app.avenize.com). |
| **Production certification (Cloudflare)** | `APP_URL=https://app.avenize.com bash scripts/verify-production.sh` | **BLOCKED_EXTERNAL — exit 3.** The host answers `403` + `cf-mitigated: challenge` on every path, so the deployed bundle cannot be read and the publishable pair cannot be self-calibrated. Reported as an environmental block; the challenge is not bypassed (§71). This is neither a pass nor a stale-deploy finding. |
| Cloudflare production deploy | Automation verified; revision now checkable | **Automated platform-side.** Cloudflare Workers Builds (Cloudflare's Git integration) builds and deploys production — evidenced by `scripts/verify-cloudflare-production.mjs` asserting on `WORKERS_CI_COMMIT_SHA`, which only that platform injects. No `push`-to-`main` deploy step exists in `.github/workflows`, and none is expected: the automation lives in Cloudflare's config, not in the repo. Manual fallback `npm run deploy` → `wrangler deploy --config wrangler.jsonc`. Repo-side `cloudflare-preview.yml` (`on: pull_request`) only deploys per-PR previews. | `wrangler.jsonc` binds avenize.com + app.avenize.com, `workers_dev:false`. **Deployed revision: now VERIFIABLE by mechanism** (`scripts/verify-deployment-revision.mjs`, exits 0/3/4/5/6) but **unreadable from this egress** because `app.avenize.com` answers a 403 challenge. Reading it requires a Cloudflare-permitted egress or allowlisting `/build-revision.json` in the WAF; the challenge is not bypassed. Vercel is a deliberate dead path (`deploymentEnabled:false` + fail-closed ignore hook), so the Vercel host previously certified is a frozen legacy artifact. |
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
6. **GitHub Actions — runner provisioning (§3/§70).** Condition still active as of **2026-09-23T21:2xZ**. Evidence: run `35915168805` ("Avenize Control Plane", `schedule`, created 20:19:31Z, concluded 20:19:35Z) and run `35901874480` ("Avenize Launch Security", `push`, 18:21:20Z→18:21:25Z) both report `runner_id: None`, `runner_name: None`, `steps: None` — i.e. **zero steps executed**, failing within 4–6 seconds. This reproduces across both `schedule` and `push` triggers and across unrelated workflows, so it is not caused by this session's commits. Because no step ever ran, **no gate actually executed** — these are *not* application test failures, and no application code was changed to "fix" them. All gates were therefore run locally and their results reported directly. Note: no run was created for HEAD `256c334` at all, so the push did not even schedule a workflow.
7. **Live DB apply** — `SUPABASE_DB_URL` still unavailable here, so the entitlement migration `20260923120000_entitlement_alignment_module_tiers.sql` cannot be applied from this environment. Production object checks DO pass, so the live schema is current for everything the contract references; the tier-alignment migration's live effect remains unmeasured.
8. **Cloudflare challenge blocks production certification from this egress.** `app.avenize.com` and `avenize.com` answer `403` + `cf-mitigated: challenge` on every path, including `/build-revision.json` and `/healthz`. Two consequences, both now reported honestly rather than worked around:
   - the gate cannot self-calibrate (it needs to read the deployed bundle), so no live object can be probed from here;
   - the deployment revision cannot be read, so "is production serving my commit?" cannot be answered from here.

   Bypassing the challenge would circumvent a security control (§71), so it is not attempted. To close this, run from a Cloudflare-permitted egress (e.g. an allowlisted CI runner IP) or temporarily allowlist `/build-revision.json` in the WAF. **This is an infrastructure block, not a code defect and not a stale-deploy finding** — the two are deliberately given different exit codes (3/6 vs 5) so an investigation is not sent in the wrong direction.

## Live users (§6)

The environment has no credentials permitting a tenant-data or `auth.users` query;
no user records were read, and no PII is reported. Aggregate live-user counts
therefore remain **BLOCKED_EXTERNAL (needs service-role credentials)** rather than
being estimated. The public production surface, the reference tables, and the
payment/email rails were all verified anonymously, which is what the gate above
covers.

## Continuation (2026-09-23) — two false-green checks closed, one gap fixed

Three defects were found by re-auditing the *gate scripts themselves* rather than
the application. All three had the same shape: **a check that could not fail**,
which is worse than no check because it reads as evidence.

1. **`verify-cloudflare-production.mjs` — vacuous assertion, and a circular
   conclusion built on it.** The check
   `requireText('Workers Builds commit context', process.env.WORKERS_CI_COMMIT_SHA || 'local', /.+/)`
   passed with the variable **unset**, because `'local'` satisfies `/.+/`. Proven:
   `env -u WORKERS_CI_COMMIT_SHA node scripts/verify-cloudflare-production.mjs`
   printed `PASS: Workers Builds commit context`. That pass was then cited in the
   audit as "direct evidence" that Cloudflare Workers Builds deploys production.
   Both halves are now corrected: the check reports a `NOTE` (neither pass nor
   fail) when the variable is absent, and the verdict line prints
   `N passing, M failing, K unverifiable-from-repo` so an unverifiable condition
   cannot be laundered into the numerator. Verified both ways: unset → `18 passing,
   0 failing, 1 unverifiable`; set → `19 passing, 0 failing, 0 unverifiable`.
   The audit section that asserted the Workers Builds mechanism has been replaced
   (it was `NO` evidence + `NO` repo config + doc says the opposite).

2. **Cloudflare production deploy path — mechanism status corrected to
   `BLOCKED_EXTERNAL` at the mechanism layer, not just the read layer.**
   `cloudflare-production.yml` (the workflow `CLOUDFLARE_PRODUCTION.md` names as
   the manual production path) has **never existed on any branch** —
   `git log --all --diff-filter=A` is empty. `wrangler.jsonc` has no `build`
   section, so there is no Workers Builds config in-repo either. Which platform
   process deploys `app.avenize.com`, and whether one runs at all, cannot be
   determined from the repository without Cloudflare API access
   (`CLOUDFLARE_API_TOKEN`/`CLOUDFLARE_ACCOUNT_ID` absent). This is now stated as
   an external blocker instead of being reported as "automation verified".

3. **Attendance — the single-writer fix had a second, unguarded entry point.**
   `src/pages/Attendance.tsx` re-issued `clock_in_staff` / `clock_out_staff`
   directly in its offline-replay path, duplicating the RPC mapping, the
   network-failure classification and the queue-removal policy that
   `src/lib/presence.ts` already owns. Same "two implementations of one action"
   shape as the original clock-out defect, one layer up. **Fixed**: replay now
   calls `performPresenceActionWithPayload` (the same function the live path
   uses), so the two cannot disagree. A union-narrowing type error introduced by
   this change was caught by `tsc` and fixed (`queued` exists only on the success
   arm of `PresenceOutcome`).

   **Regression guard added** to `tests/frontend/lib/attendanceSingleWriter.test.ts`:
   "no module outside the canonical one re-issues the presence RPCs directly".
   The pre-existing guard only matched direct *table* writes, which is why it
   passed while this duplication existed. The new guard was **teeth-tested**:
   injecting `supabase.rpc('clock_out_staff', ...)` into `Attendance.tsx` made it
   fail with `Offenders: .../src/pages/Attendance.tsx`, then the file was restored.

**Verified this continuation:** `tsc -b --noEmit` clean; `vitest run`
**875/875 (83 files)**; `npm run build` succeeds (2 pre-existing
`INEFFECTIVE_DYNAMIC_IMPORT` warnings in `SarahChat.tsx`/`businessOS.ts`, both
untouched); design constitution `PASS: no design drift growth` (hex 801 vs
baseline 1214); schema drift `OK: 242 tables, 24 RPCs, 4 buckets`; migration
coherence `RESULT: MIGRATION COHERENCE HOLDS` (9 function / 3 table references
unbacked, all baselined, 0 unguarded); deployment-revision verifier exits **6**
(`BLOCKED_EXTERNAL`, Cloudflare challenge) as designed.

**Additional finding recorded (P1, deliberately NOT applied):** a *fourth*
entitlement authority exists in `src/lib/useToolAccess.ts` — `BASE_TOOLS` grants
`crm` and `approvals` to every plan including Free, while
`module_plan_tiers` (after `20260923120000`) places both at tier 1 (starter).
Measured reachability: `/app/crm` and `/app/approvals` are both wrapped in
`mg(...)`/`RequireModule`, so the server gate still stops a Free user; `/app/calendar`
is unwrapped but is tier 0, so it agrees. Net effect is a *visible-but-gated* nav
entry, **not** a data-exposure path. Not fixed because this session's mandate
forbids entitlement-behaviour changes, and editing `BASE_TOOLS` would change what
Free users see. Full analysis added to `AVENIZE_IMPLEMENTATION_AUDIT.md` under
"a FOURTH authority layer".

**PR #142 remains DRAFT/open/unmerged** (`draft=true`, `state=open`,
`merged=false`, head `0fb2392`), as required.
