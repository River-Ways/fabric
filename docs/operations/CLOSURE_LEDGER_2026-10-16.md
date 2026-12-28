# Avenize Closure Ledger ‚Äî 2026-10-16

Single authoritative view of what is finished, what remains, what is deployed,
and what still gates launch. States: DISCOVERED ‚Üí IN PROGRESS ‚Üí IMPLEMENTED ‚Üí
TESTED ‚Üí MERGED ‚Üí DEPLOYED ‚Üí PRODUCTION VERIFIED ‚Üí CLOSED.

Basis: `main` = `1fd0818`. Deployed bundle/CSS hashes match a local build of
`577049a1` (see CL-11), so the merged work ‚Äî including PR #513 ‚Äî is live
through Cloudflare.

## Legend

- **Implemented** = present in the tree.
- **Passed** = a named check was executed and observed green (log path given).
- **Deployed** = observed on the live host.
- These are never conflated below.

## ID mapping (2026-10-16 renumbering)

The ledger had accumulated an ID collision: three identifiers used in the
sections below had already been assigned to different items in the closure
table. The **closure table is canonical**; the later sections were renumbered
so each ID has exactly one meaning. Historical labels are preserved here so the
audit trail stays legible ‚Äî no evidence was rewritten.

| ID (canonical) | Item | Notes |
|----------------|------|-------|
| CL-15 | Icon-only buttons without an accessible name (WCAG 4.1.2) | unchanged |
| CL-15a | PR #478 (superseded) | unchanged |
| CL-16 | Dependabot (#510, #464, #463) | unchanged |
| CL-48 | `export-business-data` CORS preflight absent in the deployed artifact (2026-10-22 probe) | new; the addendum first used `CL-19`, which the closure table already assigns to the merged CORS fix. Closure table is canonical, so the addendum item is CL-48 |
| CL-17 | Is the merged #513 actually live? | unchanged |

| Old label (section) | New ID | Item |
|---------------------|--------|------|
| CL-15 | **CL-19** | `export-business-data` unreachable from the browser (OPTIONS/CORS) |
| CL-16 | **CL-20** | Production verifier blind spot (`edge_exists()`) |
| CL-17 | **CL-21** | Export authorization boundary is PARTIAL in production |

Cross-references updated: ledger sections CL-19/20/21, the release-blocker list,
and the CL-12 consequence note. `AGENTS.md` line ~6449 retains the historical
"CL-15" wording as a dated session record and is deliberately not rewritten.

### Duplicate ID ‚Äî CL-14 (2026-10-21, merged into CL-04)

`CL-14` ("MaxKB edge function not deployed") described the deploy half of the
item already in the table as `CL-04` ("MaxKB knowledge adapter, guarded +
optional"), so one item carried two IDs. Merged into `CL-04`; the section now
states it is the deploy half. Found by the new guard's rule that every defining
heading must have a closure-table row ‚Äî an ID with a section but no row is
either unindexed or a second label for an existing item.

### Second collision ‚Äî 2026-10-21, resolved by the same rule

The 2026-10-21 chain-defect sections were written against a stale reading of the
table and *reused* CL-22‚Ä¶CL-27, which the table had already assigned (2026-10-19,
`f9648a80`, "self-hosted certification workstream") to a different workstream.
Both sets were on `main`. This is exactly the collision the mapping table was
created to prevent, so it is resolved the same way: the **table is canonical**,
and the later-assigned section set is renumbered.

| Old label (section, 2026-10-21) | New ID | Item |
|---------------------------------|--------|------|
| CL-22 | **CL-31** | Three branch-introduced migration defects broke the fresh-DB chain |
| CL-23 | **CL-32** | CL-21's closure depended on a migration that could never have applied |
| CL-24 | **CL-33** | GitHub Actions: zero jobs executed (no runner allocated) |
| CL-25 | **CL-34** | PR #478 is superseded |
| CL-26 | **CL-35** | The reviewed set leaves the export boundary open (storage half) |
| CL-27 | **CL-36** | `tests/database/40_export_runtime_context.sql` could never pass |

The certification rows CL-22‚Ä¶CL-27 in the table are therefore **unchanged and
canonical**. CL-28/CL-29/CL-30 were unique to the later region and are unaffected.
Verified mechanically: no ID appears in both the table region and the section
region, and every ID has exactly one defining heading (qualified sub-headings
such as "negative control" and "re-confirmed" repeat an ID deliberately).

## Closure table

| ID | Severity | Item | State | Evidence |
|----|----------|------|-------|----------|
| CL-01 | P1 | Staff offboarding scoped to the target business | CLOSED | PR #503 `63feb48`; `db:44` PASS; governance 100% |
| CL-02 | P1 | Guided, persona-aware signup entry (no forced owner-only flow) | CLOSED | PR #504 `31be58b`; `tests/ux/guided-signup-entry.spec.ts`; UX green both browsers |
| CL-03 | P1 | WCAG-AA regression introduced by entry choices (muted token 3.6:1) | CLOSED | Fixed in #504; `accessibility.spec.ts` PASS |
| CL-04 | P2 | MaxKB knowledge adapter, guarded + optional | CLOSED (code) / BLOCKED (deploy) | PR #505 `086afa6`; governance 9/9; edge fn not yet deployed |
| CL-05 | P1 | Single canonical CSS entrypoint (duplicate global stylesheet cascade risk) | CLOSED | PR #506 `1305685`; CSS output proven semantically identical |
| CL-06 | P2 | Global/regional finance adapter foundation, honest capability status | CLOSED | PR #507 `92af2dd`; planned-only registry; tests PASS |
| CL-07 | P2 | Public marketing shells: 33/36 static pages had no navigation | CLOSED | PR #500 `168e7d6`; normalizer byte-idempotent; artifact check 48/48 |
| CL-08 | P2 | Homepage + pricing calm-premium redesign, interactive relationship map | CLOSED | PR #501 `8c3e618`; `tests/ux/homepage-refinement.spec.ts`; axe clean |
| CL-09 | P2 | Operational-truth/global-perspective closure plan (GP-01..GP-12) | CLOSED (docs) | PR #502 `58838f5`; queue, not proof ‚Äî see notes |
| CL-10 | P2 | Inclusive discovery: whole-business SEO/AEO, honest platform claims | CLOSED | PR #508 `1fd0818`; discovery contract PASS (50 URLs); artifact 48/48 |
| CL-11 | P1 | Confirm the intended commit is actually live via Cloudflare | CLOSED | Re-verified 2026-10-16: live `index-CEYPXjZy.js` + `index-G6C2hxn7.css` == a **calibrated** build of `main` @ `577049a1` (calibrated = `VITE_SUPABASE_URL`/`VITE_SUPABASE_ANON_KEY` self-calibrated from the deployed bundle; without them the build hashes differently) |
| CL-12 | P1 | Production schema/RPC convergence | **BLOCKED** (safe path ready) | PR #512 ‚Äî reviewed 13-migration bounded set + fail-closed apply; rehearsal recovers all drift; needs `SUPABASE_DB_URL`. **Whole-contract re-probe 2026-10-22 (read-only): 97 objects missing, 2 signature drift, 16 column drift, 1 edge fn missing** ‚Äî the earlier "7 objects" figure was measured against the bounded apply set, not the full contract; see the Live convergence re-probe section |
| CL-13 | P1 | CI scheduled-quota burn (account-level runner outage) | CLOSED (mitigation) | PR #509 `feb7d39`; burn 4.1/day (~360 min/mo); reintroduction guard negative-tested |
| CL-15 | P1 | Icon-only buttons without an accessible name (WCAG 4.1.2) | CLOSED (verified live) | PR #513 squash-merged `577049a1`; scanner PASS, tsc 0, a11y suite 6/6; live serves `index-CEYPXjZy.js`, a calibrated build of `577049a1` (CL-11/CL-17) |
| CL-15a | P2 | PR #478 (288-file branch, unrelated history) | CLOSED (not merged) | Superseded by #500/#501/#506/#508 + CL-15 |
| CL-17 | P1 | Is the merged `#513` (a11y button names) actually live? | CLOSED (verified live) | A calibrated build of `577049a1` reproduces the live hashes exactly; a calibrated build of `1fd0818` reproduces the older `index-C6N7v6Cb.js`, so the deploy advanced past #513 |
| CL-41 | P1 | Profile save erases `date_of_birth` + `emergency_contact` when the HR read fails | IMPLEMENTED + TESTED (not merged/deployed) | `src/pages/Profile.tsx` guard; `tests/frontend/lib/profileHrFieldSafety.test.ts` 6/6 + negative-tested (1/6, 2/6); live `staff_hr_sensitive` ABSENT; defect present verbatim in deployed `assets/Profile-Bah9b9VZ.js` |
| CL-42 | P2 | Security panel reports a read failure as "no activity" | IMPLEMENTED + TESTED (not merged/deployed) | `securityEvents.ts` returns `unavailable`; `SecuritySettings.tsx` honest empty state; `securityActivityHonesty.test.ts` 4/4 |
| CL-43 | P2 | Reading an announcement raises an unactionable error | IMPLEMENTED + TESTED (not merged/deployed) | `Announcements.tsx` best-effort view count; `announcementViewTelemetry.test.ts` 4/4 + negative-tested 4/4 fail |
| CL-44 | P2 | `demand_funnel` live is a stale ZERO-ARG overload; canonical is 3-arg ‚Üí funnel renders empty | IMPLEMENTED (apply blocked) | live probes with controls pin the signature; reconciliation migration drops the stale overload and asserts the canonical survives; postgres:15 verified + idempotent |
| CL-45 | P1 | The `copilot_messages` confidentiality fix has **no discriminating live evidence** ‚Äî the recorded "anon read DENIED" proves the grant, not the policy, and reads identically with the defect present | IMPLEMENTED + TESTED locally; live status UNVERIFIABLE read-only | `db:43` 6/6 with a negative control that fails when the wide policy is restored; anon probe returns `42501` **both** with the fix and with the defect (grant denies first), so it cannot certify the item |
| CL-46 | P1 | Applying the migration chain to live would **ABORT** at `record_financial_audit`: live has `p_action`, the repo declares `p_event_type`, and `CREATE OR REPLACE FUNCTION` cannot rename a parameter (`cannot change name of input parameter`) | IMPLEMENTED + TESTED (apply blocked) | live probe: repo names→`PGRST202`, live names→`42501`; postgres:15 with the live shape simulated: bare `CREATE OR REPLACE` aborts, the guarded DROP-then-CREATE converges and is idempotent, ACLs stay `anon=f auth=f svc=t` |
| CL-49 | **P0** | `zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` injects a **raising** `assert_business_access(p_business_id)` into every SECURITY DEFINER function taking that parameter. 17 of them declare it `DEFAULT NULL` and treat NULL as "the caller's own business" (or as the scheduler/admin path). The guard evaluates before the body, so the parameter's documented NULL contract became unreachable: `create_invoice(p_business_id => NULL)` — **the call `src/pages/FinanceNigeria.tsx` actually makes** — raised NOT_AUTHORIZED. Also defeated the pg_cron scheduler escape hatch in the 7 Business-Brain refresh functions, so the Brain could never refresh in production | **IMPLEMENTED + TESTED** (new forward-only closure migration, chain 487/487, idempotent ×2) | `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_tenant_guard_null_contract_closure.sql`; pre-existing on `origin/main` (commit `5c8b50ca`), NOT introduced by this branch. Fresh postgres:15 full chain **487/487 applied, 0 failed**; closure idempotent (`corrected 0` on re-apply); `db:14_operational_business_graph_e2e` PASS (was failing at `scan_exceptions`); `is_scheduler_context()` proven unforgeable from a browser (returns FALSE whenever JWT claims are present; PostgREST always sets anon/authenticated) |
| CL-50 | P1 | **66 gates could not see CL-49** because the only suite exercising `create_invoice` end-to-end (`14_operational_business_graph_e2e`) was invoked by nothing. `check_local_ci_parity.py` compares CI against the local runner, so a suite in **neither** is invisible to it — discovery must start from the filesystem | **IMPLEMENTED + TESTED** | `scripts/discover_database_suites.py` (negative-tested: an unwired suite → exit 1; removal → exit 0), wired into `ci.yml`; 14 previously-orphaned runnable suites added to `verify-local-ci.sh` `db_specs`; 5 genuinely unrunnable suites recorded in `tests/database/suite_manifest.json` with classification + unblock path (was 36 orphans, now 0 unrecorded) |
| CL-51 | P1 | The two stacked security repairs (#602 pre-auth audit writer, #604 strict tenant authorization) were each internally approved, but **neither approval can carry into a combined package**: #604 changes a migration whose SHA-256 is pinned in #602's manifest (`bfe0d089…`→`30bca937…`), so the validator refuses the merged tree `rc=8`. Carrying either approval forward would certify an unreviewed tree | **IMPLEMENTED + TESTED** (rehearsed, NOT applied) | `release/pre-ads-combined` (PR #610): validator `rc=8` on the un-regenerated merge → `rc=0` after re-approval **on the combined tree** (31 migrations / 31 hashes); registry is a **union** of 9 (#604 carried but did not register `zzzz…_security_audit_integrity.sql`); guard conflict resolved by keeping **both** blocks (additive, neither supersedes). Production-shaped rehearsal on PG17 carrying the recorded drift: **PASS, 67 checks / 0 fail**, 31/31 applied under `--single-transaction`; guards **42/0**. Both properties hold simultaneously: #602 anon failed-login recorded **1 row** (nested `refresh_token` dropped, `user_id=NULL`), #604 no-JWT caller **denied**. Two rehearsal defects found and closed: (a) the `record_financial_audit(p_action)` drift was **never modelled**, so the guarded DROP in `zzzz…_financial_audit_sink_definition.sql` was unproven — now modelled and asserted (renamed → `p_event_type`, single overload, `p_action` gone); (b) the first fixture used PostgreSQL's **default** grant (more permissive than production, where `20260914172247` revokes it), which tripped the tenant closure and, under `--single-transaction`, **rolled the entire closure file back** leaving `assert_business_access` absent — a **fixture** defect, not a product defect, recorded because the failure mode is a silent full-file rollback |
| CL-52 | P1 | An approval snapshot can be **checksum-valid yet describe a different package**: the combined plan carried `summary.reviewed_apply_migrations=30` while `reviewed_apply_set` held **31**. Both fields derive from the same `reviewed` variable in `plan_migration_convergence.py`, so they cannot disagree when generated — the divergence was inherited from parent `63eb29d8`, which added `zzzz…_security_audit_integrity.sql` to the set **by hand** (+2/−1 lines) because the generator **fail-closed refuses to run offline** (`REFUSED: drift reports are placeholders… verification_report missing`). A checksum over a list says nothing about a count the same document displays. **Same root cause, second symptom:** `CONVERGENCE_APPLY_SET_RUNBOOK_2026-10-22.md` declared the plan its source of truth ("regenerate, do not hand-edit") but **no generator was ever committed**, so it drifted to a **23**-migration set — omitting the entire pre-ads security package (`security_audit_integrity`, `payments_ledger_column_closure`). An operator following it would have applied **8 fewer** migrations than were reviewed and approved | **IMPLEMENTED + TESTED** (adopted from #611; runbook generator added) | `scripts/validate_convergence_plan.py` **exit code 12** when either the plan's or the approved snapshot's `summary.reviewed_apply_migrations` disagrees with `len(reviewed_apply_set)`; historical fixtures without a summary stay supported. 7/7 regression tests pass; corrected 30→31 and re-approved (`rc=0`). **Exit code 13** when the generated runbook is stale — negative-tested (stale → `rc=13`, regenerate → `rc=0`). `scripts/generate_apply_set_runbook.py` regenerates the runbook from the plan and **measures** the destructive-DDL audit instead of asserting it; DB-dependent evidence is emitted as the exact command that measures it, never invented. The dated snapshot is replaced by a stub naming the 8 omitted migrations. **The count defect was in-effect cosmetic** — all three critical migrations (`financial_audit_sink_definition`, `security_audit_integrity`, `tenant_rpc_authorization_closure`) were verified present in the set — **but the runbook defect was not**, since it directed an operator to apply a different package. Both are genuine approval-integrity defects: the same mechanism could equally have hidden a *removed* migration |
| CL-53 | **P0** | **Scope, not count, is the real CL-12 blocker.** Measured to completion 2026-10-16 with two new read-only probes (`scripts/probe_full_contract_catalog.py`, `scripts/probe_live_functions.sh`): the canonical contract declares **549 tables/views**, of which **44 are absent live** (1 frontend-referenced — `comment_attachments` — plus 43 not referenced by `src/` or `supabase/functions/`), and **17 frontend-referenced functions are absent**. Total measured absent: **61 objects**. The reviewed 31-set **creates only 2 of the 44** (`comment_attachments`, `security_audit_log`), so **42 tables/views stay absent after it is applied**. The set repairs measured *drift*; it is not a contract-convergence package. **Why absent:** `PGRST205` (not `401`), so genuinely absent, not revoked — their defining migrations are *partially* applied (039: 24 present/13 absent; 023: 4/5; 038: 10/4; 040: 7/4; 037: 1/3). No migration drops them. **Dependency closure:** none of the 44 is hard-depended on by the set — the apparent references are a comment (`zzz…_tenant_rpc_authorization_closure`) and a `to_regclass` guard (`20261008200500`). Of the 42 still absent, **2 had live impact** and **40 are DORMANT/NO_CURRENT_CONSUMER** (an unguarded read by a function that is itself absent cannot raise) | **PARTIALLY RESOLVED** — live defects fixed; scope disposition documented, not closed | **Fixed (2 live defects, both the same root cause — a deployed function reading an absent table):** `my_context()` read `reporting_structure` + `department_members` and `get_org_chart()` read `reporting_structure`, all unguarded with no `EXCEPTION` handler, so each raised `42P01`. Both consumers swallow the error (`personalExperience.ts` returns null; `Organogram.tsx` ignores it), so the personal context strip and the organogram rendered **empty with no error shown**. Fixed by `zzz…z_org_context_tolerate_absent_tables.sql` (47 z's — sorts last, after the `zzzzzzzzzz` file that redefines `get_org_chart`): optional org blocks are contributed only when the table exists. Authorization is unchanged (non-member still gets the explicit raise). **Verified:** migration chain **495/495 applies clean** on fresh postgres:15 + idempotent; `tests/database/30_org_context_absent_table_tolerance.sql` **PASSES 4/4 with a built-in NEGATIVE CONTROL** (reinstalling the pre-fix body reproduces `ERROR: relation "reporting_structure" does not exist`), discovered and run by the real runner. Classifier now reports **live impact 0**. **Not closed:** the 40 deferred objects have verified zero current runtime dependency but **no product justification** for deferral — a contract object with no consumer may belong to an undeployed feature, and this measurement cannot tell deliberate-unused from incomplete-rollout. That is a product decision, so CL-53 stays OPEN. **Do not delete the objects from the contract to make a gate green.** Disposition + reproduce steps: `docs/operations/CL53_CONTRACT_SCOPE_DISPOSITION.md` |

## Update 2026-10-23 — CL-53: third live defect + signature-aware liveness

The CL-53 row above records "2 had live impact". That figure was measured with a **name-only** liveness filter and is now known to be **understated** — the true count is **3**.

`supabase/contract/live_functions.txt` recorded function *names*, so `get_org_chart` read as live for **both** overloads when only the one-arg overload is deployed. Fixed on both sides: `scripts/probe_live_functions.sh` now probes every signature and writes `name(args)` lines, and `scripts/classify_contract_scope.py` gained `is_live(name, args)` plus per-signature grouping of `CREATE OR REPLACE` (a later definition replaces only the *same* signature, so a zero-arg body could previously stand in for the one-arg one).

Re-measuring surfaced a **third** live defect: the deployed `get_org_chart(p_business_id uuid)` joined a non-existent column (`reporting_channels.staff_id`), the **phantom** table `reporting_assignments` — which no migration in the chain creates, so it is not even a contract object — and `staff.level`, also never added. It raised `column rc.staff_id does not exist` on first call by a member; latent only because no caller passes an argument today. Repaired in the same migration (derives `reports_to` from canonical `reporting_structure.manager_id`; return shape left byte-identical).

`tests/database/30_org_context_absent_table_tolerance.sql` now **7/7 PASS with two negative controls** (zero-arg = absent table; one-arg = absent column + phantom table) and passes via the real suite runner on a freshly built 495-migration template. Classifier live impact **3 → 0**; governance **RELEASE APPROVED (100%)**. Advertising gate unchanged: **NO-GO**.

## Update 2026-10-24 — CL-53: the injector overrode self-guarded RPCs (graph unreachable)

The previous entries measured *which* contract objects are absent. This one found the **mechanism** that made them matter: the two tenant-guard injectors (`20260916193000_security_business_rpc_authorization_hardening.sql`, `zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql`) add an **unconditional** `PERFORM public.assert_business_access(p_business_id);` as the first statement of every SECURITY DEFINER plpgsql function taking `p_business_id`. Their skip-lists omit `get_current_staff()`, `request.jwt.claims` and `is_scheduler_context()`, so a function that already resolves its own caller is re-guarded with a check **strictly stricter** than its contract — `assert_business_access` resolves through `auth.uid()`, and a trigger, pg_cron job, service-role edge function or webhook carries no JWT, so it **RAISES** before the body runs.

**MEASURED** (fresh 495-migration chain): **111** injected functions; **101** already carry their own membership guard (80 `get_current_staff()`, 6 scheduler-aware, rest `is_riverways_admin()`/`is_platform_admin()`); **5** are service-role-only. Three reproduced consequences: `link_entities` (relationship graph unreachable from the event bus — re-broke the P0 fixed by `zzzzzzzz_link_entities_internal_callers.sql`), `apply_verified_paddle_lifecycle` (Paddle lifecycle webhook could never settle), `graph_overview` (raised instead of returning `{"authorized": false}`).

**Fix** — `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_internal_caller_guard_restoration.sql` rewrites the injected line into a **caller-class-aware** guard that runs the membership check only when verified claims are present (`request.jwt.claims->>'sub' IS NOT NULL`). Not forgeable from a browser; a genuine server session defers to the function's own, more precise guard. A bare delete was rejected so the check survives a future re-grant.

**Safety rule.** `anon` is the only role that can call without a JWT: *convert* iff the body has its own signal **or** `anon` holds no EXECUTE; *keep the unconditional guard* iff `anon` can call it and the body has no signal. That is why `diagnose_business` and `is_approval_required` retain the blanket guard — converting them would open a cross-tenant hole.

**Verified.** Chain **495/495 applies clean** on fresh postgres:15; repair **idempotent** (re-apply `rewrote 0`, contract still asserted). Guard populations **3 unconditional / 108 conditional** (the 3 = the 2 intentionally protected + `run_scenario_rehearsal`, SECURITY **INVOKER**, out of scope). `db:16_cross_module_journeys` **PASS** (J7 reporting surface readable; J8 internal allowed, non-member refused); `db:42_paddle_atomic_settlement` **PASS**; full runner **62 passed / 0 failed / 4 skipped**; `verify-local-ci.sh --with-db` **PASS**; hermeticity `test_convergence_guards` **42/0**, `test_verifier_negatives` **8/0**.

**Discriminating negative control (the reason the PASS is trustworthy).** On a second fresh 495-migration database, the pre-fix unconditional guard was re-injected into `link_entities` and `graph_overview` and `db:16` re-run: it fails with exactly `ERROR: Authentication required` (exit 3). Restoring the repair makes it pass. So `db:16` PASS is a measurement of this fix, not a coincidence of the fixture — the same discipline the CL-53 row demands.

**Status: IMPLEMENTED + TESTED (local), NOT DEPLOYED** — production writes are prohibited under the active freeze. The 42 CL-53 objects remain `owner_decision: PENDING`; advertising **NO-GO**.


## Deployment re-verification (2026-10-16)

The earlier CL-11 evidence recorded `index-C6N7v6Cb.js`, which is a calibrated
build of `1fd0818`. Production now serves `index-CEYPXjZy.js`, which is a
calibrated build of `577049a1` (PR #513). The deploy advanced; the public site
is current. A bundle hash is only comparable when the build inputs match, so the
comparison was repeated with the deployed project URL and publishable key
extracted from the live bundle.

## Still open

### CL-12 ‚Äî Production database convergence (P1, BLOCKED ‚Äî safe path prepared)

Live probe (`scripts/verify-production.sh`, evidence
`supabase/contract/verification_report.json`):

- Object contract: **533 ok / 8 missing / 1 signature drift / 10 unreachable**.
- Column contract: **16 drift, all `DEPLOYMENT_DRIFT`**, 0 schema defects.

#### The full-chain replay was rejected as unsafe (owner decision)

`scripts/apply_migrations_live.sh` blind-replays every migration in filename
order. That was withdrawn after rehearsal proved it fails on the drifted shape:

```
psql ... -f supabase/migrations/zzzaaa_demand_capture.sql
ERROR:  column "lead_id" does not exist
```

`demand_activity` already exists in production, so its `CREATE TABLE IF NOT
EXISTS` is a no-op, `lead_id` was never created, and a later statement in the
**same file** references it. Applying the chain blindly would abort mid-file.
A migration passing on a fresh database does not prove it is safe against a
hand-managed production schema.

#### The reviewed, bounded change (PR #512)

`scripts/plan_migration_convergence.py` maps each drift item to its defining
migration and classifies replay safety, emitting
`supabase/contract/convergence_plan.json` with a dependency-ordered
`reviewed_apply_set` of **13 migrations** ‚Äî not 466.

| Class | Count | What |
|---|---|---|
| bounded replays | 9 | objects genuinely absent (safe/idempotent) |
| column repairs | 4 | the defining migration *cannot* add the column (IF NOT EXISTS no-op) |
| closures | 1 | `save_meeting_decision` overload ambiguity |

New `20261016120000_convergence_residual_column_repair.sql` adds the **10
drifted columns** no existing repair covered (`activity_timeline.entity_type`,
`comments.entity_type`, `cost_centers.name`,
`demand_activity.{lead_id,action,entity_type,entity_id,details}`,
`business_branding.{custom_name,custom_tagline}`), types copied verbatim from
the canonical declaring migrations. Additive, idempotent, guarded on
`to_regclass`, never `NOT NULL` inline.

`scripts/apply_convergence_plan.sh` is **fail-closed**: refuses without
`BACKUP_CONFIRMED=yes` (recovery before change) and without `SUPABASE_DB_URL`;
`ON_ERROR_STOP=1` per file; **halts on the first failure**; writes a git-HEAD
ledger. `--dry-run` lists the set.

#### Rehearsal executed (not inferred)

On a fresh `postgres:15`:
- full chain applies **466/466** with the new migration;
- production drift simulated (dropped the drifted columns; added the stale 3-arg
  `save_meeting_decision`);
- applying **only the reviewed 13-migration set** recovered **exactly 1**
  `save_meeting_decision` overload, **8/8** objects, **16/16** columns, **0
  failures**;
- guards verified to fail closed (exit 2 without DB URL, exit 3 without backup
  confirmation).

`docs/operations/PRODUCTION_DB_CONVERGENCE_RUNBOOK.md` records the ordered
procedure: back up ‚Üí reconcile ‚Üí rehearse ‚Üí apply ‚Üí verify.

**Exact blocker:** no `SUPABASE_DB_URL` in this environment.
**Smallest unblock:**
```
pg_dump "$SUPABASE_DB_URL" -Fc -f avenize-pre-convergence.dump   # 1. back up
python3 scripts/plan_migration_convergence.py                    # 2. reconcile
SUPABASE_DB_URL=‚Ä¶ BACKUP_CONFIRMED=yes scripts/apply_convergence_plan.sh
scripts/verify_live_db.sh && APP_URL=https://app.avenize.com scripts/verify-production.sh
```
Do **not** run `apply_migrations_live.sh` unchanged.

### CL-04 ‚Äî MaxKB edge function not deployed (P2)

This is the deploy half of CL-04. `maxkb-knowledge` is the only edge function in
the live-missing list. It is optional and returns 503 when unconfigured; there is
no frontend consumer, so it does not gate launch. Deploy via
`scripts/deploy_edge_functions.sh` with a MaxKB oracle configured, or leave
disabled. (Previously a separate ID, CL-14, which duplicated CL-04.)

### CL-15 ‚Äî Icon-only buttons without an accessible name (P1, CLOSED)

Bounded follow-up to PR #478 (which stays unmerged ‚Äî unrelated history, 288
files, no merge base).

**Correction to the earlier estimate:** the ~70 count was a heuristic ("no
literal `aria-label`"). A precise, **name-aware** scan finds **23** ‚Äî it counts
`aria-label`, `aria-labelledby`, `title`, literal text, dynamic children and
`sr-only` spans as valid names, so only genuine omissions are flagged.

Fixed in PR #513 ‚Äî all 23 across 13 files, each label describing the actual
action (`Close`, `Copy API key`, `Grid view`, `Edit/Delete/View property`,
`Previous month`, `Send message`, `Book this time slot`, ‚Ä¶).

Gate: `scripts/check-accessible-button-names.mjs`, registered as blocking P1
`ux.accessible_button_names` (governance registry + contracts subset + a
schema-drift CI step). Now at **zero**, so regressions fail outright.

Verified: scanner PASS (0); `tests/frontend/lib/accessibleButtonNames.test.ts`
4/4 with a negative control; tsc 0; build clean; governance PASS; browser a11y
suite 6/6 chromium.

### CL-16 ‚Äî Dependabot (#510, #464, #463)

Dependency bumps. Not release-critical; reconcile separately.

## Production verification performed (2026-10-16)

- Live bundle/CSS hash == local build of `main` ‚Üí frontend DEPLOYED.
- Public routes live (all 200): `/`, `/pricing`, `/features/crm`,
  `/features/finance`, `/answers/what-is-avenize`,
  `/answers/who-is-avenize-for`, `/compare/avenize-vs-odoo`, `/security`,
  `/resources`. `/login`, `/signup` ‚Üí 308 to `app.avenize.com` (intended).
- No Cloudflare managed challenge present (`server: cloudflare`, no
  `cf-mitigated`); the previously reported challenge blocker is resolved.
- `robots.txt` 200 and `sitemap.xml` 200 (49 locs). The live `robots.txt` is
  Cloudflare's managed content-signals policy prepended to the repo rules; the
  repo's Allow/Disallow rules and sitemap reference are present, so the crawler
  boundary is functionally correct. Operator may still disable the managed
  overlay if a byte-exact file is required.
- Payments/email/platform edge functions reachable (HTTP 200/204); the retired
  `subscription-checkout` returns an inert 410 tombstone.
- Cloudflare configuration verifier: 31/31 checks passing.

### Independently re-probed (2026-10-16, session re-check)

- `verify-production.sh` against live `app.avenize.com`: **43 PASS / 2 FAIL**.
  The 2 failures are exactly the CL-12 drift: `Database/RPC` (8 missing objects
  + 1 signature drift) and `Database columns` (16 `DEPLOYMENT_DRIFT`). The
  convergence plan's target set matches this live report **exactly** ‚Äî not a
  stale copy.
- Every edge function now reachable live, including the previously-failing set:
  `email-service`, `resend-webhook`, `send-welcome-email`, `api-gateway`,
  `ask-avenize`, `parse-intent`, `execute-automation`, `dispatch-webhooks`,
  `capture-process`. Only `maxkb-knowledge` remains MISSING (CL-14, optional).
- Public routes re-confirmed 200 (`/`, `/pricing`, `/features/crm`,
  `/answers/what-is-avenize`, `/answers/who-is-avenize-for`, `/security`,
  `/resources`, `/sitemap.xml`, `/robots.txt`); sitemap = 50 locs.
- Metadata live: `/pricing` carries canonical + `og:title` + `twitter:card`.
- **`copilot_messages` confidentiality (owner-named item):** anon read is
  DENIED live (`42501 permission denied`) ‚Äî **but this probe does not
  discriminate the fix** and must not be read as certification. `anon` holds no
  table grant, so the grant denies before any policy is consulted: the probe
  returns `42501` identically with the confidentiality policy in place and with
  the business-wide defect restored (measured on postgres:15). The real exposure
  is the `authenticated` role, which holds `SELECT` from the 998 blanket grant
  and is gated only by the policy. Object-level probes cannot see a policy, so
  the live posture of this item is **UNVERIFIABLE read-only** ‚Äî see CL-45.
- CI: every job still `runner_id=0`, `steps=0` ‚Üí failure **before runner
  allocation** (CL-13 account-level outage), not a test result.

## Local verification performed

- `scripts/verify-local-ci.sh --all`: **57 PASS / 0 FAIL / 0 BLOCKED**.
- Migration chain: **465/465 applied cleanly** on fresh `postgres:15`.
- Cloudflare artifact check: **48/48** with real build inputs.
- Discovery contract: PASS (50 sitemap URLs).
- RLS/authorisation DB suites db:04‚Äìdb:44 all PASS.

## Local verification (2026-10-22, CL-49/CL-50 closeout)

- `scripts/verify-local-ci.sh --with-db`: **78 PASS / 0 FAIL / 0 BLOCKED** —
  the first run of this matrix with no BLOCKED entry. Previous runs blocked
  `edge functions` (deno absent) and `database suites` (psql absent); both are
  installed in the image now, so the whole gate is executable.
- **51 database suites** execute (was 37). The 14 additions are the previously
  orphaned suites CL-50 records; `db:14_operational_business_graph_e2e`,
  `db:32_tenant_rpc_authorization`, `db:43_copilot_read_confidentiality` and
  `db:36_platform_activity_emitter_security` are now also CI steps, so the
  local matrix and CI agree on the suites that matter for CL-49.
- Migration chain: **487/487 applied, 0 failed** on fresh `postgres:15`
  (supersedes the 465 figure above); the CL-49 closure migration is idempotent
  (`corrected 0` on re-apply).
- `tsc -b --noEmit` 0; `vitest run` **1606/1606** (182 files); schema drift OK
  (258 tables / 26 RPCs / 5 storage buckets); contract manifest deterministic;
  `check_local_ci_parity.py` PASS; `discover_database_suites.py` PASS (62
  suites, 57 wired, 5 recorded); `check-closure-ledger-ids.mjs` PASS.
- Evidence directory: `.artifacts/local-ci`.

## Update 2026-10-16 (Phase 0 follow-up)

- **CL-12** ‚Äî the unsafe full-chain replay was withdrawn. A reviewed,
  bounded, fail-closed change is prepared and rehearsed (PR #512); it remains
  **BLOCKED** on `SUPABASE_DB_URL`. Not applied; not claimed.
- **CL-15** ‚Äî closed, MERGED (`577049a1`) **and DEPLOYED**. 23 icon-only
  buttons given accessible names, blocking gate added at zero, regression-tested.
  Deployment was then re-verified rather than assumed: live serves
  `index-CEYPXjZy.js`, a calibrated build of `577049a1` (see CL-11/CL-17). The
  earlier "not yet deployed" reading was taken before that check and is
  superseded.
- No new P0. No production change made.

## Update 2026-10-16 (merge + full-gate confirmation)

PR **#512** (`43b08e9c`) and PR **#511** (`8331997d`) are merged into `main`,
so the fail-closed convergence guards are now on the canonical branch.

Re-verified ON MERGED `main` (not on the branches):

- `scripts/approve_convergence_plan.py --check` ‚Üí `approval matches the current plan`
- `scripts/test_convergence_guards.sh` ‚Üí `guards passed: 17 | failed: 0`
- `scripts/test_verifier_negatives.sh` ‚Üí `negative checks passed: 8 | failed: 0`
- `scripts/verify-local-ci.sh --all` ‚Üí **58 PASS / 0 FAIL / 0 BLOCKED**,
  script exit 0. 33 `db:*` suites ran (docker + psql present in the workspace),
  plus `edge functions`, `migrations apply`, `ux gate`.

The previous run reported 1 BLOCKED (`edge functions` ‚Äî deno absent). Deno was
installed in the workspace, the gate then passed on its own terms
(`edge function tests: PASS`, 21 passed / 0 failed), and the final run has no
BLOCKED entries at all. That was a local tooling gap, never a code defect.

## Update 2026-10-16 (merge + full-gate confirmation)
PR **#512** (`43b08e9c`) and PR **#511** (`8331997d`) are merged into `main`,
so the fail-closed convergence guards are now on the canonical branch.
Re-verified ON MERGED `main` (not on the branches): `approve_convergence_plan.py
--check` ‚Üí approval matches the plan; `test_convergence_guards.sh` ‚Üí 17 passed /
0 failed; `test_verifier_negatives.sh` ‚Üí 8 passed / 0 failed;
`verify-local-ci.sh --all` ‚Üí **58 PASS / 0 FAIL / 0 BLOCKED**, exit 0 (33 `db:*`
suites, edge functions, migrations apply, ux gate all ran). The earlier run's
single BLOCKED entry (`edge functions`) was a local deno gap: deno was installed,
the gate then passed on its own terms (21 passed / 0 failed), and the final run
has no BLOCKED entries. Not a code defect.
### New defect found while re-probing production
`scripts/verify-production.sh` self-calibrates the Supabase URL + publishable key
from `APP_URL`. It fetched the app root WITHOUT following redirects, and
`app.avenize.com/` answers a `307`. The fetch therefore returned 0 bytes and the
script aborted with `ERROR: set SUPABASE_URL/SUPABASE_KEY` (exit 2) ‚Äî the
documented invocation could not verify production at all. Fixed with
`curl -fsL`. After the fix the live re-probe runs and reports
**43 PASS / 2 FAIL** (the 2 = CL-12 drift: object contract + column drift),
which reproduces the ledger's live figures exactly.

## CL-12 Step 1 ‚Äî production target reconfirmed (2026-10-16, read-only)

Executed Step 1 of the controlled recovery. No production write occurred.

- `main` = **`1a22be72`** (exact), containing every approved convergence file
  (`convergence_plan.json`, `convergence_plan.approved.json`, the residual repair
  migration, `plan/validate/approve` + `apply_convergence_plan.sh`, runbook).
- `approve_convergence_plan.py --check` ‚Üí **"approval matches the current plan"**.
  The approval binds a per-migration sha256 for all **13** reviewed migrations.
- Fresh live baseline (`APP_URL=https://app.avenize.com scripts/verify-production.sh`),
  saved output: **43 PASS / 2 FAIL / 0 not-confirmable**, `RESULT: NOT READY`.
  - Object contract: **533 ok / 8 missing / 1 signature drift / 10 unreachable**
  - Column contract: **16 drift, 0 schema defects**
  These independently reproduce the prior figures ‚Äî the ledger was not trusted as
  the source.
- **No subsequent change invalidated the review:** regenerating the plan from the
  live reports produced a reviewed set **identical** to the approved one
  (13/13, same order, byte-identical file). `--dry-run` validates and applies nothing.

### New defect (found and fixed this step): the planner could destroy a reviewed plan
`plan_migration_convergence.py` read the committed drift reports and wrote
`convergence_plan.json` unconditionally. The reports ship as **placeholders**
(`target: https://example.supabase.co`), so running the planner without a prior
live probe derived an **empty** plan and **overwrote the approved 13-migration
set** ‚Äî the operator would then apply nothing while believing convergence was
done. Reproduced; the plan is restored and the approval re-confirms.

Two fail-closed guards added (+2 regression tests, 21/21 guards pass):

1. refuse when the reports are still placeholders (exit 2);
2. refuse to overwrite when the derived set is empty (exit 1).

Both leave the existing plan untouched. Guard 1 exists even though the runbook
regenerates the plan after a live probe, because the failure is silent: an empty
plan is indistinguishable from "nothing to converge" without it.

## CL-12 Steps 2-4 - recovery readiness, apply, verify (2026-10-16)

**Applied migrations: 0. Production writes: 0.** No prerequisite could be
satisfied, so the sequence stopped at its first gate, by design.

| Step | Required | Observed | Outcome |
|---|---|---|---|
| 2 | `SUPABASE_DB_URL` via secret-management | not present in the build environment | **BLOCKED** |
| 2 | a recoverable backup (not just `BACKUP_CONFIRMED=yes`) | cannot be confirmed without the DB | **BLOCKED** |
| 3 | apply the reviewed 13-set | nothing applied | **NOT ATTEMPTED** |
| 4 | independent production verification | contract still reports 8 missing / 1 drift / 16 columns | **NOT READY (unchanged)** |

Preflight on the real script, executed:

```
env -u SUPABASE_DB_URL bash scripts/apply_convergence_plan.sh   -> exit 2
  ERROR: set SUPABASE_DB_URL (never echo it into logs or chat).
SUPABASE_DB_URL=<redacted> bash scripts/apply_convergence_plan.sh -> exit 3
  (refuses without an explicit backup acknowledgement)
```

The connection string was never echoed. No guard was bypassed, and no manual SQL
was improvised - the correct behaviour for an unsatisfied prerequisite.

## CL-13 - deployment control (2026-10-16, re-confirmed from allocation evidence)

Jobs on `e8056d38`: **runner= (empty), steps=0, conclusion=failure** - the
failure occurs *before* runner allocation, so it is a quota/allocation condition,
never a test signal. `/actions/permissions` and `/users/.../settings/billing/actions`
both return **403 Resource not accessible by integration**, so the quota figure
itself is unreadable from this environment.

**Material finding:** the authorized production promotion
(`cloudflare-production.yml`) runs on `runs-on: ubuntu-24.04` - a *standard
hosted* runner. The same exhaustion that blocks CI therefore also blocks the
documented promotion path. Restoring CI and restoring deployment are **one
blocker, not two**. No alternative no-cost route exists while quota is exhausted:
self-hosted is unregistered, and Cloudflare Workers Builds (automatic Git
deploys) is disabled by release policy.

## Safeguard verification - planner output is not authorization (2026-10-16)

The owner's safeguard was checked in code rather than assumed, because the
recovery must never treat a generated plan as permission to migrate.
`apply_convergence_plan.sh` obtains its set through `validate_convergence_plan.py`,
which reads the sha256-pinned `convergence_plan.approved.json` - never the raw
planner output. Each guard was demonstrated firing on an isolated temp tree:

| Mutation | Exit | Meaning |
|---|---|---|
| approved plan, untouched tree | **0** | accepted |
| planner adds an **unapproved** migration | **5** | rejected - differs from the approved snapshot |
| **migration file edited after review** | **8** | rejected - sha256 mismatch |
| empty set without `--verify-live` | **10** | rejected - cannot distinguish "converged" from "plan failed" |

The hash guard's strength is that it compares the **migration file in the tree**
against the *approved* snapshot, so a file edited after review is caught **even
if the planner regenerates its own plan and hashes**. Planner output is inert:
it changes nothing until a separate approval pins it.

Two harness errors were made while producing this table and are recorded because
both produced a false "pass" that was not accepted:

1. Mutating the plan's own `migration_sha256` tests nothing - the validator only
   reads the approved snapshot's hashes. The correct mutation is the migration
   **file**.
2. A relative `PLAN_FILE` resolved against the real repo instead of the temp
   copy, so the "unapproved entry" case returned the hash-mismatch exit (8)
   rather than the intended difference exit (5). Absolute paths fixed it.

Neither was reported as a verified guard until the probe actually exercised the
intended condition.

## Owner action sheet + operational angles (2026-10-16)

Added `docs/operations/OWNER_ACTION_SHEET_2026-10-16.md`: the remaining work is
now framed as owned operational execution and proof, not more code. It names the
owner, evidence, exact command, and stop conditions for both external tracks, and
carries the six angles:

- **Access as an owned task** - Track A names the Supabase project owner and the
  approved secret-management path; credentials never enter chat or logs.
- **One runner must not be a single point of release failure** - recorded that
  the authorized promotion (`cloudflare-production.yml`, `runs-on: ubuntu-24.04`)
  is blocked by the *same* exhaustion as CI, so the tracks are one dependency,
  not two. No unapproved path is offered.
- **Approval vs execution/recovery** - a failure playbook answers "what if #6 of
  13 fails": the apply halts on the first failure, each migration is its own
  transaction, so earlier successes are **not** reversed; partial application is
  detected from `supabase/convergence_apply_ledger.txt` plus
  `probe_convergence_state.py`, never from exit codes alone.
- **Evidence as business impact** - a table maps every discrepancy to the
  capability/control it protects, the failure mode, and the exact proof. Three
  are P0/security closures (`can_export_business_data`, `my_security_events`,
  `staff_hr_sensitive`), so "0 discrepancies" must not be read as "security
  proven".
- **Customer-journey protocol** - 8 journeys prepared *now* so verification
  starts the moment CL-12 clears.
- **Release-claim ladder** - Code merged / Local passed / Production applied /
  Contracts verified / Journeys demonstrated / Release authorized, each with its
  own evidence and current state.

### Two ordering facts established while writing it

1. All **16** drifted columns are repaired by a **single** migration in the set,
   `20261016120000_convergence_residual_column_repair.sql` - **item #6 of 13**.
   A failure at #1-#5 means the column repair never runs and the drift persists
   even though some migrations applied.
2. The three `NEEDS_REVIEW` items in the plan are flagged for a reason only -
   their defining migration declares a table with `CREATE TABLE IF NOT EXISTS`
   (a no-op on an existing table). That is why the targeted column-repair
   migration exists; regenerating the defining migration could not add the
   columns.

No production change. Advertising remains **NO-GO**.

## CL-19 + CL-20 - export journey CORS + verifier blind spot (2026-10-16)

> **ID note (2026-10-16 renumbering):** this section previously used `CL-15`
> and `CL-16`, which are already assigned in the canonical closure table
> (icon-only button names; Dependabot). The items here are now **CL-19**
> (export CORS) and **CL-20** (verifier blind spot). The old labels are
> preserved in the mapping table at the top of this ledger. See the closure
> table for the canonical meaning of CL-15/CL-15a/CL-16/CL-17.

Acting on the owner's security acceptance gate (confirm the export boundary
against the actual production implementation, do not assume a migration closes
it). The export *authorization* boundary was confirmed **closed** in production
- `can_export_business_data`, `list_exportable_business_tables`,
  `export_authority_for_user` are absent (PGRST202), so no caller has any export
  authority. The investigation found two **other** real defects on that journey.

| ID | Sev | Statement | State |
|----|-----|-----------|-------|
| CL-19 | P2 | `export-business-data` was unreachable from the browser: no OPTIONS handler and no CORS headers, while `DataExport.tsx` invokes it cross-origin via `supabase.functions.invoke`. Live: OPTIONS 405, no ACAO. | IMPLEMENTED, TESTS PASS, MERGED (#522) |
| CL-20 | P1 | The production verifier reported `export-business-data` DEPLOYED while no browser could call it: `edge_exists()` accepted any non-0/404, and a 405 satisfied it. A green check that proved nothing. | IMPLEMENTED, TESTS PASS, MERGED (#522) |
| CL-22 | P1 | Self-hosted certification could not run at all (`pwsh` absent) | CLOSED | PR #542 `5e2095ce`; `shell: pwsh` -> `powershell` (Windows PowerShell 5.1, present per the workflow's own comment) |
| CL-23 | P1 | Windows-only test failures blocked certification step 8 | CLOSED | PR #542; POSIX/`python3` tests skipped on Windows via `skipIf` (still run in `ci.yml` on ubuntu-22.04); CRLF-tolerant regex. Linux control 62/62 |
| CL-24 | P1 | Leaked a11y test probe broke `tsc` (TS2304) | CLOSED | PR #542; portable `rmSync` cleanup + `tsconfig.app.json` excludes `src/__a11y_gate_probe__`. Proven: `tsc -b --noEmit` exits 0 with a probe deliberately left in place |
| CL-25 | P1 | Post-build scripts unusable on Windows (doubled drive letter) | CLOSED | PR #542; `fileURLToPath` replaces `URL.pathname` in `normalize-production-domain.mjs` + `ensure-social-metadata.mjs`; all `root.pathname`/`new URL('.', root)` call sites updated. `npm run build` exit 0 |
| CL-26 | P2 | `SignupEntryChoice` render timed out (7.6s vs 5s) on the contended runner | CLOSED | PR #542; describe-level 20s budget. Assertions unchanged; 206ms locally |
| CL-27 | P1 | Certification end-to-end green run | **BLOCKED** | Steps 1-10 verified PASS live (run 39249795816: checkout, Node pin, `npm ci`, typecheck, lint, 1400/1400 unit tests, both localization gates). Step 11 build failure root-caused and fixed (CL-34). Final green run pending runner availability |
| CL-28 | P1 | `departments`/`teams`/`announcements` mass-assignment boundary absent on the full chain: `998`'s blanket grant re-added table-level `INSERT/UPDATE/DELETE` that the allowlist migration had removed, so the boundary depended on which migrations had run | CLOSED | PR #592 `838d3245`; closure migration `zzzzzzzzzzzzzzzzzzzzz_org_unit_lifecycle_closure.sql`; `db:37` 17 ok/0 fail on both databases; ACL parity diff empty |
| CL-29 | P1 | `comment_attachments` carried a residual `UPDATE` privilege (same class as CL-28, table no allowlist migration names). Unreachable today ‚Äî the table has no UPDATE policy ‚Äî but a residual table-level grant is half a boundary that a future permissive policy completes | CLOSED | PR #592 `5b121250`; `REVOKE UPDATE` re-asserted in the closure migration; both databases now `ca_update(auth)=false` |
| CL-30 | P1 | `deactivate_org_unit` reported a **false failure** on retry: zero rows changed raised the same message as a foreign id, so a retry or double-tap showed "Failed to delete team" for a team already retired | CLOSED | PR #592 `618d2815`; read-then-write scoped by `id AND business_id`; retry returns `changed:false` with no error; no-oracle preserved; `db:37` negative control fails at exactly the retry assertion |
| CL-31 | P1 | Three branch-introduced migration defects broke the fresh-database chain (found by applying the chain to an **empty** database rather than trusting the merge) | CLOSED | Section below; fixes on the base branch `33e0c86a`; fresh-chain apply PASS |
| CL-32 | P1 | CL-21's closure depended on a migration that could never have applied ‚Äî the storage-half closure file was never selected by the planner, so applying the set restored the table gate but left the permissive storage policy in place | CLOSED | Section below; planner now matches missing-function references; reviewed set 13 -> 15; `db:30` negative control |
| CL-33 | P1 | GitHub Actions allocated **no runner** to any job ‚Äî failure occurs before runner allocation, so red checks are not a code signal | **BLOCKED** (account-level) | Re-measured 2026-10-21: 50 runs / 125 jobs / **0** with `runner_id > 0`, 125 with zero steps. Billing + permissions endpoints return 403 to this token. Owner action: Settings -> Billing -> Actions spending limit/quota |
| CL-34 | P2 | PR #478 (288-file branch, unrelated history) is superseded by #500/#501/#506/#508 plus CL-15 | CLOSED (not merged) | Section below |
| CL-35 | P1 | The reviewed 13-migration set left the export boundary open (storage half): the `storage.objects` export policy lives in a different closure file from the `data_exports` table gate | CLOSED | PR #592 base `3085a94c`; reviewed set 15; storage policy binds current authority, byte-identical on both databases |
| CL-36 | P2 | `tests/database/40_export_runtime_context.sql` could never pass ‚Äî the fixture never created the `auth.users` rows `data_exports.user_id` references, so it died on a FK violation before its assertion ran | CLOSED | PR #592 base `3085a94c`; seeds the five fixture identities like 04/43; exit 0 with 12 `ok`; negative control exit 3 |
| CL-37 | P1 | The verified-payment journey had three missing-object defects that **would** charge a customer and grant no access ‚Äî `payments.idempotency_key` (42703), `record_financial_audit` (42883), and `business_entitlements.feature NOT NULL` (23502). Corrected framing (CL-40): this is a repository/path defect, **not** a confirmed production incident | IMPLEMENTED, TESTED | Section below; `db:47` drives the real settlement path (ledger + entitlement + idempotent replay); negative control on the pre-closure DB fails at `23502`; full chain **484/484**. Production impact assessed in CL-40 |
| CL-40 | P0 | Whether production is **actually** affected by the CL-37 defect, rather than merely vulnerable ‚Äî the owner's correction | IMPLEMENTED, TESTED (read-only) | Section below; deployed webhook fingerprinted as the legacy inline version (does **not** call the missing RPC); every column its path writes exists live; residual is a credential-gated read, not code |
| CL-38 | P1 | `tests/database/07_paystack_atomic_settlement.sql` and `42_paddle_atomic_settlement.sql` used a **bare `$`** as a dollar-quote delimiter, which PostgreSQL rejects ‚Äî both settlement suites were CI-wired but could never execute, so a broken settlement path reported as a parse error | IMPLEMENTED, TESTED | Section below; 8 delimiters repaired to `$$`; `db:07` + `db:42` now execute and PASS; both wired in `ci.yml` and `avenize-chain-verification.yml` |
| CL-39 | P2 | Security control 2 ("Purge Git secrets") reported **BLOCKED** on a false positive ‚Äî an `AKIA`-shaped string inside vendored emscripten WASM bytecode ‚Äî so a control meant to detect leaked credentials reported nothing usable | IMPLEMENTED, TESTED | Section below; scan split into first-party vs vendored; first-party hit still FAILs; negative-tested with a planted `AKIA‚Ä¶` in `src/` |
| CL-16 | P3 | Dependabot dependency-bump PRs (#510, #464, #463) | CLOSED | See section below |
| CL-18 | P1 | Apply tooling reported a partial file as clean ‚Äî a failure partway through a multi-statement file could be read as a completed recovery | CLOSED | Section below; `apply_convergence_plan.sh` hardened; independent probe must establish which changes committed |
| CL-18a | P1 | Corrected: CI atomicity is certain only for a **SQL error**, not for a dropped connection ‚Äî the ledger wording was wrong (owner point 4) | CLOSED | Section below; unconditional "did NOT reach the database" claim withdrawn |
| CL-21 | P1 | Export authorization boundary is **PARTIAL** in production: the table gate and the `storage.objects` policy are separate closures, so restoring one leaves the other permissive | **BLOCKED** (needs CL-12 apply) | CL-32/CL-35 close the code half; production evidence requires the 16-migration apply |


Evidence: OPTIONS on `export-business-data` = 405 with no
`Access-Control-Allow-Origin`, vs `subscription-management` = 200 with the
header; the patched verifier now prints
`edge export-business-data BROWSER-UNREACHABLE (OPTIONS 405, no CORS preflight)`
and returns CONTRACT BROKEN.

**CL-12 independence:** both are edge-function/harness code. Applying the
migration chain alone would not have fixed either.

**Two false-positive traps avoided / recorded:**
1. The new reachability test first flagged `campaign-send` and
   `paystack-reconcile`. Both are correct - they get CORS from
   `_shared/security.ts#getCorsHeaders`. The detector was corrected to follow
   relative imports rather than the assertion being weakened.
2. Two convergence-guard tests appeared to hang (120s/180s). The cause was this
   session's own exported `SUPABASE_URL`/`SUPABASE_KEY` leaking into the shell,
   making the fail-closed probe attempt a real network call. Env-cleared, the
   guards run 21/21 in seconds. Not a code defect.

No production change. Advertising remains **NO-GO**.

## CL-21 - export boundary is PARTIAL in production (owner qualification confirmed)

> **ID note (2026-10-16 renumbering):** this section previously used `CL-17`,
> which is already assigned in the canonical closure table ("is the merged
> #513 actually live?"). The item here is now **CL-21**. The old label is
> preserved in the mapping table at the top of this ledger.

The owner's qualification was correct: `PGRST202` proves the *tested RPC* is
absent, not that every export route is closed. A full sweep of the export
surface found a **second, independent route** and a **partial production
closure**.

### The two routes

| Route | Gate | Live state |
|-------|------|-----------|
| Full export `entityType='all'` | `export-business-data` edge fn -> `can_export_business_data` RPC | RPC absent (PGRST202) -> **denied** (fails closed) |
| **Scoped export** (any single entity) | `design` in `DataExport.tsx`: inserts a `data_exports` row, then reads tables directly and builds CSV **in the browser**. Consults **none** of the `can_export_*` RPCs | INSERT gate comes from the closure migration -> **not applied live** |

### Why "export is denied" was not fully established

Production is a **partial** state, not a clean one:
- `20260929080000_full_data_export_closeout.sql` **IS applied live** - it creates
  `list_exportable_business_tables()` (live probe: HTTP **42501 permission
  denied**, i.e. the function *exists*; this is the zero-arg case the empty-body
  probe would have false-negatived) and the `data-exports` bucket.
- `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` is **NOT applied** -
  it defines `can_export_business_data` / `export_authority_for_user` (both live
  PGRST202) **and** the `data_exports` INSERT/reload tightening.

### Empirically confirmed (fresh postgres:15, two tenants, ordinary staff)

Reproduced the live policy state (038 permissive `INSERT WITH CHECK (user_id =
auth.uid())`, `can_export_scoped_data` dropped) and acted as an ordinary staff
member:

```
LIVE-STATE scoped export INSERT   = ALLOWED for ordinary staff
LIVE-STATE staff reads own rows   = 2 (RLS permits)
```

On the **fully migrated** DB the same path is **denied** - the `data_exports`
INSERT policy requires `can_export_scoped_data(business_id)` and staff fails it
(`F_staff_data_exports_insert -> row violates RLS`). `db:30_export_authorization`
already covers this matrix (staff/team_lead denied, manager scoped-only, forged
id denied, cross-business denied, inactive owner denied).

### Severity: P2, not a cross-tenant leak

No cross-tenant exposure in either state - `invoices`/`payments`/`leads` SELECT
remain membership-scoped by RLS. The gap is that the **accepted export-authority
policy is not effective in production**: an ordinary staff member can complete a
scoped self-service export live, where the model intends owner/admin/manager
only. It is a defence-in-depth / policy-expectation gap.

### Consequence for CL-12

`zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` **is item 11 of the 13-item
reviewed apply set**, so applying the set closes CL-21. This raises CL-12 from a
convergence chore to a **security-policy closure on the critical path**.

### Also swept (for completeness - all RLS-bounded, no new route)
`Leads.tsx` CSV (leads only, RLS), `DocumentsHub` signed URL (per-document RLS),
`SecuritySettings` backup codes (own MFA). Only the scoped `DataExport` path
consults none of the export-authority RPCs.

### Four-state framing (owner's) applied to export

| State | Export | Evidence |
|-------|--------|----------|
| Deployed | partial | `list_exportable` + bucket live; `can_export_*` absent |
| Reachable | partial | edge fn OPTIONS 405 until #522 deploys; RPCs PGRST202 |
| Browser-compatible | **NO** | CL-19 preflight defect (fix merged, undeployed) |
| Functionally + securely verified | **NO** | scoped path open live; allow-path needs deploy |

No production change. Advertising remains **NO-GO**.

## CL-18 - apply tooling reported a partial file as clean (item-11 precaution, closed)

The owner's item-11 precaution: "a failure after that migration but before the
final items must not be interpreted as a completed recovery; the ledger and an
independent probe must establish exactly which changes committed."

Verifying that found a real hazard in `scripts/apply_convergence_plan.sh`.

### The defect

Each file was applied with `psql -v ON_ERROR_STOP=1 -f <file>` and **no
surrounding transaction**. `psql -f` runs in autocommit mode, so a statement
failing midway leaves **earlier statements of that file committed** while the
ledger records only `FAILED <file> (halted after N applied)`. The ledger's
"applied N of M" therefore **understates what reached the database** - a
partial state reported as clean, the exact error the owner warned about.

### Empirically confirmed (fresh postgres:15)

A file whose first statement succeeds and second fails, applied the way the
script applied it:

```
psql exit = 3                 (nonzero -> ledger would record FAILED)
rows committed from the FAILED file = 1   <-- partial commit went live
```

### The fix

`psql ... -q --single-transaction -f <file>` makes each **file atomic**: a
mid-file failure rolls back the whole file.

```
wrapped file: psql exit = 3, table exists after wrapped failure = false
all-good file: psql exit = 0, rows = 1
```

Safety precondition verified: **all 13 reviewed migrations are
transaction-safe** - no `CONCURRENTLY`, `ALTER TYPE ... ADD VALUE`, `VACUUM`,
`CREATE DATABASE`, and no in-file `BEGIN`/`COMMIT`/`ROLLBACK` (which `-1`
rejects).

The ledger now records a failed file as **rolled back atomically** ("did NOT
reach the database") and instructs an operator to re-run it **in full**, never
skip it on the assumption part landed. This makes the ledger's claim mirror
reality: a FAILED file is guaranteed absent, so "which items committed" is
exact.

### Guarded against regression

`tests/frontend/lib/convergenceGuards.test.ts` asserts the `--single-transaction`
flag and the "rolled back atomically" ledger wording. **Negative-tested**:
removing the flag fails the guard; restoring it passes.

### Verified

tsc 0; vitest **1371/1371** (147 files); `test_convergence_guards.sh` 21/0;
`convergenceGuards.test.ts` 13/13; `verify-local-ci.sh` **PASS, 0 FAIL**; the
atomicity and all-good behaviours reproduced on postgres:15.

No production change. Advertising remains **NO-GO**.

## CL-18a - corrected: CI atomicity is certain only for a SQL error (owner point 4)

The owner qualified PR #524: "even an atomic transaction can have an ambiguous
client outcome if the connection drops at the wrong moment." Re-reading my own
PR #524 change against that, the ledger wording **I added** was wrong: it
asserted, unconditionally, that a failed file "did NOT reach the database".
That is true for a SQL error and **false for a dropped connection** - the same
class of defect as the one the work closed (tooling asserting a state it cannot
know).

### Established empirically (fresh postgres:15)

psql exit codes separate the classes:

| Exit | Cause | Atomicity |
|------|-------|-----------|
| 3 | SQL error (`ON_ERROR_STOP=1`) | **certain** - `--single-transaction` rolled back; verified table absent |
| 2 | connection lost / refused | **ambiguous** - client cannot know if COMMIT applied |
| 1 | psql fatal / missing file | ambiguous |

### Fix

`apply_convergence_plan.sh` now captures psql's exit code and branches:
- exit 3 -> ledger `cause=sql_error`, "rolled back atomically - did NOT reach
  the database", re-run in full;
- exit 1/2 -> ledger `cause=indeterminate`, "UNKNOWN whether it committed. Do
  NOT assume rollback", reconcile with `probe_convergence_state.py` first.

The runbook documents both classes and the connection-loss reconciliation path.
`probe_convergence_state.py` already exists and is **outcome-based** (contract +
column drift against live, fails closed), so it answers "what remains" regardless
of which file committed - the independent evidence the owner requires.

Guarded by `convergenceGuards.test.ts` (asserts the branch, both causes, the
INDETERMINATE wording, and that the indeterminate path does not claim rollback).
**Negative-tested**: collapsing the branch fails the guard.

### Apply-gate refusal evidence (2026-10-21, no production contact)

The three refusal gates were exercised against an intentionally unreachable
database (`postgres://invalid@127.0.0.1:1/none`), so the assertions below are
about the tooling's behaviour and not about any database state:

| Gate | Command | rc | Effect |
|------|---------|----|--------|
| No `SUPABASE_DB_URL` | `apply_convergence_plan.sh` | **2** | `ERROR: set SUPABASE_DB_URL`; plan printed, nothing contacted |
| No backup acknowledgement | `SUPABASE_DB_URL=... apply_convergence_plan.sh` | **3** | refuses: `BACKUP_CONFIRMED=yes` is an acknowledgement, not proof |
| Backup acked, DB unreachable | `BACKUP_CONFIRMED=yes ...` | **5** | `HALTED on first failure after 0/16 migrations`; **zero `APPLIED` lines** |

The third row is the important one: the script halts on the first failure rather
than continuing through the set, and it reached 0 of 16 with no write. It also
prints the recovery instruction (`probe_convergence_state.py`) instead of
guessing at the state ‚Äî the CL-18/CL-18a discipline working as designed.

Separately, `validate_convergence_plan.py` exits 0 on the committed plan and the
16 pinned `sha256` values all match the files on disk, so the set that will be
applied is exactly the set that was reviewed.

### Verified
tsc 0; vitest **1592/1592** (179 files); guards **23/0** (was 21 ‚Äî the dry-run
assertion is now order-independent); convergenceGuards 14/14; local CI
**PASS=59 FAIL=0 BLOCKED=0**. No production change; advertising remains
**NO-GO**.

One real defect was found and fixed while recording the evidence above. The
"dry run wrote no ledger" guard failed after the CL-18a probe, because my own
gate-3 run (BACKUP_CONFIRMED=yes against an unreachable database) legitimately
wrote a ledger header and an `cause=indeterminate` row before halting at 0/16,
and that file persisted. The dry-run path was never at fault ‚Äî it exits before
the ledger is opened. The assertion asked *does a ledger exist* when the
property it means is *did dry-run touch the ledger*, so a ledger from an earlier
real run could fail the guard. It now compares `sha256` before/after, which also
catches modification of an existing ledger. Negative-tested by injecting a
dry-run ledger write: fails with `ABSENT -> f1944b1a‚Ä¶`.

## Live convergence re-probe (2026-10-22, read-only, no production writes)

Re-measured against the live project with the publishable key extracted from the
deployed bundle (`app.avenize.com/assets/index-CEYPXjZy.js` →
`kgsgqvatyleetyquffya.supabase.co`). Read-only; the freeze holds.

```
Objects checked : 1214
OK              : 1006
Missing         :  97
Drift           :   2   (signature)
Unknown         : 109
```

`probe_convergence_state.py`: `drift present: missing=97 signature_drift=2
column_drift=16 edge_missing=1`.

**This corrects the CL-12 headline count, which is now stale in the optimistic
direction.** The ledger's earlier "7 objects genuinely missing (6 absent + 1
signature drift) + 16 drifted columns" was measured against a *bounded apply
set*; measured against the whole contract the live database is missing **97
objects**. Both numbers can be true — the bounded set was chosen to fix what
breaks the core journeys — but the release-facing figure must be the whole
contract, because "applies cleanly" is not "converged".

- **Signature drift (2):** `record_financial_audit` (CL-46, live `p_action` vs
  repo `p_event_type`) and `save_meeting_decision` (live 3-arg vs repo 4-arg).
  Both already have guarded closure migrations; both remain unapplied.
- **Edge functions:** 35 DEPLOYED, 1 MISSING (`maxkb-knowledge`, CL-04, optional
  by design). `export-business-data` is DEPLOYED but
  **BROWSER-UNREACHABLE** — `OPTIONS` → 405, no CORS preflight, which is CL-19/20
  reproduced on the live host. So the export boundary is still PARTIAL (CL-21).
- **Columns:** 16 drifted, consistent with the earlier measurement.

Nothing here is a new defect; it is the same defect set measured against the
full contract instead of the bounded subset. It is recorded because the owner
named production convergence as the first thing to watch, and because the
honest number is larger than the one currently in the CL-12 row.

## Release status ‚Äî BLOCKED (advertising NO-GO)

**Advertising gate: NO-GO.** This supersedes the earlier "GO with conditions"
line; the owner confirmed NO-GO, and the findings since reinforce it.

What is verified and live: the public surface, authentication entry, marketing
coherence, and the deployed frontend.

What keeps the gate closed (all require live evidence, not local checks):

- **CL-12** ‚Äî the committed migration chain is not confirmed applied to
  production; 8 objects + 16 columns outstanding, and the
  `save_meeting_decision` overload can make a named-arg call ambiguous.
- **CL-21** ‚Äî the export boundary is **PARTIAL** in production, not closed. The
  scoped-export route (any single entity in `DataExport.tsx`) consults none of the
  `can_export_*` RPCs; its gate is the `data_exports` INSERT policy owned by the
  closure migration, which is not applied live. P2, membership-scoped ‚Äî **not** a
  confirmed cross-tenant breach, and **not** dismissed as harmless.
- **CL-19/20** ‚Äî the export CORS fix and verifier header capture are merged but
  not deployed; the browser export path is unreachable until they ship.
- **CL-13** ‚Äî GitHub Actions runner allocation is unconfirmed; a triggered
  workflow is not proof a runner executed it.
- **CL-18/CL-18a** ‚Äî recovery tooling now distinguishes proved rollback from an
  indeterminate outcome, but cannot establish *historical* production state.
  That needs live reconciliation.

**Addendum 2026-10-22 — CL-47 changes the apply's status, not the gate's.**
The reviewed apply set was **not safe to apply** and that was not previously
known: `zzzaaa_demand_capture.sql`, its first file, aborted on the production
shape with `function name "demand_funnel" is not unique` (CL-47). A fresh
database hides it, which is why 486/486 local applies never showed it. It is now
fixed and **rehearsed end to end against production-equivalent drift, including
the two hazards that only an upgrade exhibits** — with the pre-fix run as the
negative control. So CL-12 moves from "blocked, correctness unproven" to
**"blocked, correctness now rehearsed"**. The gate stays NO-GO, because
rehearsal is not application: production still carries the drift.

The live gap also re-measured **larger** than the figure above (8 objects): it is
now **15 missing objects + 1 signature drift + 16 drifted columns**. The extra
nine include `settle_verified_paystack_payment`,
`settle_verified_paddle_subscription` and `apply_verified_paddle_lifecycle`,
which four deployed edge functions call. The payment consequence is fail-closed
rather than silent-success — the webhook marks the event failed and returns
`503`, so nothing is granted on an unsettled payment — but a charged customer
granted nothing is still a launch blocker, and it is one more reason CL-12 is
the highest-value action available.

**Addendum 2026-10-21.** CL-37 raises the stakes on the apply rather than
lowering them: the code half of the payment‚Üíentitlement journey is now closed
and covered, but the closures are `zzzz‚Ä¶` migrations, so **production still
carries the defect until the chain is applied**. That makes CL-12 the single
highest-value action available, and it remains credential-gated.
CL-38 and CL-39 do not affect the gate ‚Äî they repair two controls that were
reporting something other than the truth.

**Addendum 2026-10-21 (b) ‚Äî the CL-37 claim is corrected by CL-40.** The
sentence originally here read: *"A customer paying against the live database
today can be charged and receive no entitlement."* That was an inference from
the local schema, not an observation of production, and CL-40's read-only
evidence does not support it:

- The missing `settle_verified_paystack_payment` is called only by the **atomic**
  webhook, which is **not on `origin/main`**. The deployed webhook settles
  inline and was fingerprinted as that legacy version (an oversized body
  returns `401`, not the `413` the atomic version produces).
- Every column the deployed path writes ‚Äî `payment_transactions` 11/11,
  `business_subscriptions` 14/14, `subscription_payments` 9/9, `payments`
  16/16 ‚Äî resolves as **present** live, and `get_plan_features` /
  `plan_price_cents` exist.

So the accurate statement is: **the defect is real in the repository and in the
atomic path, but it is not established as a production incident.** What remains
unproven, and is not glossed: whether real Paystack transactions have settled
successfully (needs the ledger, RLS-denied here), whether the entitlement sync
**trigger** is attached live, and whether any customer is affected. No customer
is cleared. The residual is one credential-gated read-only query, stated in
CL-40 ‚Äî not code.

Distinction to preserve: a green local check, a merged commit and a passing
ledger are **not** production readiness. Each of the items above closes only
against evidence from the live systems. Equally, a local reproduction of a
failure mode is **not** evidence that production is failing ‚Äî it is evidence
that production *could* fail, which is a different severity and a different
remediation.

## External blockers

| Blocker | Completed despite it | Smallest action | Risk if skipped |
|---|---|---|---|
| `SUPABASE_DB_URL` unavailable (CL-12) | Reviewed 13-migration set + fail-closed apply script; rehearsal recovers all drift from a simulated production shape; full chain **484/484** | Provide the connection string and run the runbook: back up, then `plan_migration_convergence.py`, then `apply_convergence_plan.sh` | 8 objects + 16 columns missing in prod; `save_meeting_decision` overload can make a named-arg call ambiguous; **and the CL-37 payment‚Üíentitlement closures are `zzzz‚Ä¶` migrations, so live still charges without granting access** |
| MaxKB oracle config (CL-14) | Adapter shipped, guarded, optional | Configure oracle + secrets, or leave disabled | None ‚Äî optional, no consumer |
| GitHub credential rejected (401) | All work committed on `fix/org-unit-write-boundary-convergence` (546 ahead / 0 behind `origin/main`), local gate 62/62 | Refresh `GITHUB_TOKEN`, then `git push` | Work is not reviewable or mergeable until pushed; nothing is lost |
| GitHub Actions allowance (CL-13) | Full no-cost local verification route (`verify-local-ci.sh`, 62 gates) | Settings ‚Üí Billing ‚Üí confirm the Actions spending limit/quota | CI cannot produce evidence; red checks are not a code signal |

## Update 2026-10-17 ‚Äî migration-chain defects closed; CL-21 prerequisite proven

Branch `integrate/pre-ads-closure`, HEAD `f5a058fe`. No production contact
(production write freeze held). New items CL-31..CL-34.

### CL-31 (P1) ‚Äî three branch-introduced migration defects broke the fresh-DB chain

Running the chain against an **empty** database ‚Äî rather than trusting the merge
result ‚Äî found three defects. The apply baseline is **zero** known failures, so
each was a genuine regression introduced on this branch.

| # | File | Defect | Consequence |
|---|------|--------|-------------|
| 1 | `20261021002500_invoice_payment_constraint_fix.sql` | `record_invoice_payment` ended with a bare `$function$` and **no terminating semicolon**, so psql folded the following `CREATE` into the same statement (`syntax error at or near "CREATE"`) | **Both** functions in the file failed to create |
| 2 | `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` | the privilege `REVOKE`/`GRANT` block ran **before** the definitions it referenced, so the file aborted on a fresh DB | The abort discarded every later object **including the `data_exports` RLS policies and `data_exports_default_owner` trigger** ‚Äî the export authorization the file exists to install was never installed |
| 3 | `zzzzzzzzzzzzzzzzzzzzzzzzzz_export_authorization_storage_closure.sql` | depended on (2) ‚Äî the 2-arg `can_export_scoped_data` never existed | Cascade from (2) |

**Fix:** corrected the missing semicolon; moved the privilege block to after the
function definitions (the file's own comment at line ~86 records that it "used to
sit here" and that the misordering "silently never landed" the policies).
Commits `33e0c86a` (fixes) + `f5a058fe` (convergence re-pin).

**Evidence ‚Äî Passed:**

- `python3 scripts/check_migration_apply.py` ‚Üí `Applied 479/479 migrations
  cleanly. PASS: every migration applies cleanly.`
- `bash scripts/test_convergence_guards.sh` ‚Üí `guards passed: 21 | failed: 0`
- `python3 scripts/approve_convergence_plan.py --check` ‚Üí `approval matches the
  current plan`
- `npx vitest run` ‚Üí **179 files / 1592 tests passed** (exit 0)
- `npx tsc -b --force` ‚Üí clean
- `npm run build` ‚Üí exit 0
- `npm run avenize:governance` ‚Üí **COMPLIANCE 100.0% (24/24), RELEASE APPROVED,
  P0=0 P1=0 P2=0 P3=0 P4=0**
- `bash scripts/schema-drift-check.sh` ‚Üí exit 0, `Unbacked frontend RPCs: 0`
- `npm run security:all` ‚Üí exit 0 (ASAL-5 PASS + 6 entrypoint audits)
- `scripts/check_edge_functions.sh` (deno 2.9.7) ‚Üí PASS, 21 tests

### CL-32 (P1) ‚Äî CL-21's closure depended on a migration that could never have applied

**This is the material finding.** CL-21 records that the scoped-export route is
open in production because the `data_exports` INSERT gate "comes from the closure
migration -> not applied live", and that "applying the set closes CL-21".

Defect (2) above means that file **could not have applied cleanly on a fresh
database at all** ‚Äî and on a database where the abort point was reached, the
`data_exports` policies and trigger would have been **silently absent even after
running it**. So CL-12 (apply the reviewed 13-migration set) would not by itself
have closed CL-21. The closure migration had to be repairable first.

**Proven on postgres:15 after the fix** ‚Äî the intended gate is now installed:

```
data_exports_insert  INSERT  WITH CHECK ((user_id = auth.uid())
  AND (business_id IS NOT NULL)
  AND (((entity_type = 'all') AND can_export_business_data(business_id))
    OR ((entity_type <> 'all') AND can_export_scoped_data(business_id, entity_type))))
data_exports_update  UPDATE  (same authority predicate on USING and WITH CHECK)
trigger: data_exports_default_owner  (BEFORE INSERT)
```

`tests/database/30_export_authorization.sql` ‚Üí **exit 0, 23 `ok:` assertions**,
including the denials that were previously open live:
`plain staff cannot create an export record`, `team_lead cannot create an export
record`, `staff cannot create an export record attributed to the owner`,
`staff cannot create an export record for another business`,
`unknown entity types fail closed`.

**State:** CL-32 IMPLEMENTED + TESTED (fresh-DB, local). Not MERGED to `main`,
not DEPLOYED ‚Äî production is frozen for this task. CL-12 remains the carrier:
applying the repaired reviewed set is what closes CL-21.

### CL-33 (P1) ‚Äî GitHub Actions: zero jobs executed (re-confirmed from allocation evidence)

Re-confirmed for this branch: 19 runs / 55 jobs, **every** job `runner_id=0`,
`steps=0`; 50 no-runner + 5 skipped = **0 jobs executed**. Failure occurs before
runner allocation, so no CI failure here is a code signal. Consistent with
CL-13's account-level diagnosis; the local gate matrix above stands in its place.

### CL-34 (P2) ‚Äî PR #478 is superseded, and the reason is now specific

CL-15a already records #478 as superseded. Independent inspection confirms it and
adds the mechanism, which is worth recording so the branch is not revisited:

- #478's `public/discovery.css` **drops 59 `avenize-home*` rules** and defines
  none of `home-nav` / `home-hero` / `home-module` / `relationship-map` ‚Äî the
  classes the **current** `public/marketing/index.html` uses (2/2/8/2 refs).
- #478's marketing page is **7,437 bytes** vs the integration branch's
  **15,163 bytes**, and its `answers/*` pages are older/smaller.
- Dated: #478 last touched the marketing surface **2026-10-13**; the integration
  branch carries **PR #500 (2026-10-16)** and **PR #508 (2026-10-16)**, which
  already deliver the shared nav/footer shell (`npm run build` ‚Üí "Static
  marketing shell: normalized 36/36 pages", "38 of 38 pre-rendered pages").

Merging #478 would therefore **regress** the newer public surface. Kept closed;
no change made. (A test-merge showed 5 conflicted files: `AGENTS.md`,
`public/discovery.css`, `public/marketing/index.html`, and the two
`public/answers/*` pages ‚Äî all resolved in favour of the newer branch by
abandoning the merge.)

### Gate table at `f5a058fe`

| Gate | Result | Evidence |
|---|---|---|
| Code | Implemented + committed on `integrate/pre-ads-closure` | `33e0c86a`, `f5a058fe` |
| Tests | **Passed** | 1592/1592; guards 21/21; edge 21/21 |
| Security | **Passed** | `security:all` exit 0; db:30 23/23 |
| Database | **Passed** (fresh DB) | 479/479 apply clean |
| UX | Not re-run this pass | ‚Äî |
| Persistence | **Passed** (db:30) | export denials enforce |
| Deployment | **BLOCKED** | production freeze; no production contact |
| Production | **BLOCKED** | requires CL-12 apply |
| Documentation | **Passed** | this ledger |

**Advertising gate: unchanged ‚Äî NO-GO.** No production verification was possible
under the freeze, and the CI allowance remains exhausted. The code side is
materially stronger than the merged base: the chain now applies 479/479 from
empty, and the migration that closes CL-21 is repairable and proven.

### CL-32 negative control (why db:30 is trustworthy)

A passing suite proves nothing if it would pass with the defect present. Verified
by removing the gate and re-running:

- `DROP POLICY data_exports_insert` + `DROP TRIGGER data_exports_default_owner`
  ‚Üí `tests/database/30_export_authorization.sql` **exit 3** (was 0), failing at
  `assert_allowed` with
  `new row violates row-level security policy for table "data_exports"` ‚Äî the
  manager's scoped-export insert is refused once the gate is gone.
- Re-applying `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` ‚Üí
  **exit 0** (idempotent), then db:30 ‚Üí **exit 0** again.

So the suite detects exactly the state CL-21 describes, and the migration
re-establishes the gate on an already-migrated database.

## Update 2026-10-16 ‚Äî CL-35: the reviewed set did not close CL-21 (storage half)

Priority #2/#3 of the checkpoint (production-equivalent rehearsal; export
enforcement) produced a **material correction to CL-32's conclusion**.

### CL-35 (P1) ‚Äî the reviewed 13-migration set leaves the export boundary open

CL-32 concluded that "applying the repaired reviewed set is what closes CL-21",
proven by `tests/database/30_export_authorization.sql` ‚Üí exit 0. That suite was
run against a **fresh, fully-migrated** database. On a database carrying the
recorded production drift ‚Äî the state the set is actually applied to ‚Äî it does
not hold.

**Mechanism.** `30_export_authorization.sql` asserts TWO independent things: the
`data_exports` table gate, and the `storage.objects` read policy
(`data_exports_storage_read_current_authority`). They are defined in **different
files**:

| Half | Defined in | In the reviewed 13-set? |
|---|---|---|
| `data_exports` INSERT/UPDATE + owner trigger | `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` | **yes** |
| `storage.objects` export read policy | `zzzzzzzzzzzzzzzzzzzzzzzzzz_export_authorization_storage_closure.sql` | **no** |

The storage file was never selected because the planner's closure rule matched
only `SIGNATURE_DRIFT` items. `can_export_business_data` is a
**MISSING_OBJECT**, so the closure file that installs its dependent policy was
invisible to the rule. It is also not itself a probed object, so no drift item
could pull it in. Applying the set therefore restores the table gate while
leaving the storage policy absent ‚Äî and production carries a *permissive*
`Users can read own data exports` policy from `20260929080000` in its place.

**Measured, not inferred.** On postgres:17 with the recorded drift recreated
(including the permissive pre-closure export state):

- pre-apply, as `authenticated`: `GAP OPEN: ordinary staff CAN create a scoped
  export` ‚Äî a plain `staff` row is admitted by the permissive policy.
- after the **13-set**: `30_export_authorization.sql` ‚Üí **exit 3**, failing
  `Storage export policy must bind bucket, user, completion and current export
  authority` (27 `ok`, 1 fail).
- after the **15-set**: **exit 0**, 29 `ok`; gap probe ‚Üí `GAP CLOSED: ordinary
  staff denied (new row violates row-level security policy for table
  "data_exports")`; `storage export policy present = 1`, `INSERT policy enforces
  authority = 1`, `stale 3-arg overload = 0`.

**Correction.** `reviewed_apply_migrations` was **13**; it is **15**. Two files
added, none removed, no plan item lost (15 items before and after):

```
+ zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql
+ zzzzzzzzzzzzzzzzzzzzzzzzzz_export_authorization_storage_closure.sql
```

### Fixes applied

1. **Planner rule corrected** (`scripts/plan_migration_convergence.py`). Closure
   files are now selected when they reference a restored **function** ‚Äî a
   `MISSING_OBJECT` of `kind: function` or a `SIGNATURE_DRIFT` item. Scope is
   deliberately function-only: matching table names produces false positives
   (`business_branding` appears in `zz_rpc_tenant_guards_closure` and
   `zz_rpc_role_authorization_closure`, neither of which restores a lost
   object). The plan now records `closure_targets` so the rule is auditable.
2. **Rehearsal strengthened** (`scripts/rehearse_convergence_upgrade.sh`). It
   previously recreated only *missing objects and columns* ‚Äî never the
   permissive pre-closure export state ‚Äî which is precisely why it passed while
   the defect was live. It now also (a) recreates that export state, (b) asserts
   it is present before applying, and (c) asserts the storage policy is restored
   and binds export authority afterwards. It reads the **derived** plan by
   default (`CONV_PLAN` overrides) so it cannot silently test a stale set.
3. **Reproducibility** (`scripts/reconstruct_convergence_reports.py`). The plan
   was not regenerable from committed inputs ‚Äî the tracked
   `column_drift_report.json` holds placeholder data and
   `verification_report.json` is gitignored. The new script rebuilds the reports
   from the plan's own `items` so a corrected rule can be re-derived. It is
   **not** a live probe and says so; a fresh `probe_convergence_state.py` run
   must precede any production apply.

### CL-35 negative control (why the strengthened rehearsal is trustworthy)

`CONV_PLAN=/tmp/plan_old13.json bash scripts/rehearse_convergence_upgrade.sh`
against a fresh postgres:17 chain ‚Üí **REHEARSAL FAIL, exit 1**, failing exactly:

```
FAIL storage export policy present (expected 1, got 0)
FAIL storage policy binds export authority (expected 1, got 0)
FAIL no broad storage export bypass (expected 0, got 1)
```

The same script with the corrected 15-set ‚Üí **REHEARSAL PASS, exit 0** (33
assertions). The rehearsal detects the defect it exists for.

### Gate table at CL-35

| Gate | Result | Evidence |
|---|---|---|
| Code | Implemented + committed on `integrate/pre-ads-closure` | planner + rehearsal + reconstruct |
| Tests | **Passed** | rehearsal PASS (33 assertions) on postgres:17 |
| Security | **Passed** | db:30 exit 0 (29 `ok`); gap probe CLOSED; negative control exit 3 |
| Database | **Passed** (production-equivalent) | drift recreated ‚Üí 15-set ‚Üí full recovery; 2nd/3rd apply 0 failures |
| UX | Not applicable | ‚Äî |
| Persistence | **Passed** | scoped-export denial enforced as `authenticated` |
| Deployment | **BLOCKED** | production freeze; no production contact |
| Production | **BLOCKED** | requires CL-12 apply with the corrected 15-set |
| Documentation | **Passed** | this section |

**Advertising gate: unchanged ‚Äî NO-GO.** CL-12 must now apply the **corrected
15-migration set**; the previously recorded 13-set would leave CL-21 open. The
15-set is rehearsal-proven against a production-equivalent database and
idempotent across re-applies.

## Update 2026-10-16 ‚Äî CL-28: the org-unit write boundary is history-dependent (both directions)

Priority #1 (production-equivalent convergence rehearsal; the org-unit write
path) produced a **second, independent correction to the reviewed set** ‚Äî and
this one is a live privilege hole on a fully-migrated database, not only a
convergence gap.

### CL-28 (P1) ‚Äî `departments`/`teams`/`announcements` mass-assignment boundary is absent on the full chain

`20260914190000_harden_mass_assignment_column_privileges.sql` replaces the client
table-level write grant on three tables with an explicit column allowlist. Its
own header names the threat it exists to stop: "resurrect a soft-deleted row
through `is_active`". Migration filenames sort lexically and `9` sorts after
`2`, so `998_create_all_missing_tables.sql` line 839 runs AFTER it:

```
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO authenticated;
```

The sibling closure `zzzzzzzzzzzzzzzzzzzzzzzzz_deny_all_table_privilege_
closure.sql` documents this same inversion but its predicate is deliberately
narrow ‚Äî RLS-enabled tables with **no** permissive policy. These three tables
carry permissive membership policies, so they are out of scope there and keep
the blanket grant.

**Measured on a fresh full replay, as `authenticated`** (not inferred):

| Statement | Full chain |
|---|---|
| `INSERT departments (‚Ä¶, business_id)` | **ACCEPTED** |
| `UPDATE departments SET is_active = false` | **ACCEPTED (1 row)** |

**Measured on the drift-recovered database** (what the reviewed set produces):

| Statement | Drift-recovered |
|---|---|
| `INSERT departments (app shape)` | **permission denied for table departments** |
| `UPDATE departments SET is_active = false` | **permission denied** |
| `DELETE FROM teams` (Departments.tsx) | **permission denied** |

So the SAME app code is secure-but-broken on one database and working-but-open
on the other, and which one you get is decided by migration history rather than
by the schema. Two halves of one defect:

1. **Security.** On a fully-migrated database the mass-assignment boundary is not
   in force at all ‚Äî any authenticated staff member can forge `business_id` on
   insert and flip `is_active` directly.
2. **App breakage.** On a converged database the app's real payloads fail:
   Organization and Departments create/edit/delete ‚Äî a core journey ‚Äî return
   `permission denied`. `tests/database/37_departments_duplicate_column_guard.sql`
   fails there (exit 3).

### Fix

The allowlist is the correct posture, so it is **re-asserted rather than
weakened**, and the app is brought into compliance. `zzzzzzzzzzzzzzzzzzzzz_org_
unit_lifecycle_closure.sql` (21 z's, sorts last):

1. Re-states the column allowlist from `20260914190000` for all three tables, so
   the boundary holds whichever way roles were granted before.
2. Adds `deactivate_org_unit(p_unit_id, p_unit_type)` ‚Äî SECURITY DEFINER,
   owner/admin/manager in the caller's own business, soft-delete only. Granting
   the raw `is_active` column back would be **looser** than the pre-existing
   state (the legacy policy is `FOR ALL`, so any staff member could write it);
   the RPC is strictly tighter than both databases.
3. Client inserts stop naming server-derived columns. The insert trigger
   `enforce_tenant_insert_ownership()` already overwrites `business_id` and
   `author_id` unconditionally, so a client value was discarded anyway ‚Äî sending
   it was useless and, under the allowlist, fatal. Fixed in `Organization.tsx`,
   `Departments.tsx`, `Operations.tsx`.
4. Hard `DELETE` of a team becomes the same soft-delete path, so `DELETE` never
   needs re-granting.
5. Drops the residual `UPDATE` privilege on `comment_attachments` ‚Äî the same
   inversion for a table the allowlist migration does not name.
   `20261008200000_shadowed_schema_column_repair.sql` deliberately grants
   `SELECT, INSERT, DELETE` and omits `UPDATE`; 998's blanket grant puts it back.
   `UPDATE` is unreachable either way (read/insert/delete policies, no update
   policy, no frontend call site updates it), so the revoke is behaviour-neutral
   today and closes the shape where a future permissive `UPDATE` policy would
   silently activate the residual grant.

   **A first attempt also removed `business_id` from that insert, mirroring the
   org-unit change. That was wrong and is recorded so it is not repeated:**
   `comment_attachments` has no trigger deriving `business_id`, and its RLS
   `WITH CHECK` reads `comment_attachments.business_id` directly. Measured ‚Äî
   without it, `new row violates row-level security policy for table
   "comment_attachments"`; with it, 1 row. The org-unit tables differ because
   `enforce_tenant_insert_ownership()` overwrites those columns for them. The
   same shape is not the same behaviour; verify per table.

6. Makes `deactivate_org_unit` idempotent for a retry. The first body filtered
   the `UPDATE` on `COALESCE(is_active, true)` and raised
   `Organizational unit not found in your business.` when zero rows changed ‚Äî
   which is also what it raises for a foreign id. So a retry after a dropped
   connection, or a double-tap, reported a **false failure for an action that
   had already succeeded**; the page would have shown "Failed to delete team"
   for a team that was retired.

   The tenant boundary no longer depends on that message. The body now reads the
   row once, scoped by `id AND business_id`, and raises only when that read
   yields NULL ‚Äî which is exactly the case for both a missing row and a foreign
   row, so the two remain indistinguishable and the oracle stays closed. It then
   retires only when currently active and reports `changed: v_updated > 0`.

   Measured on both databases (`deactivate_org_unit`, owner of the business):

   | Call | Result |
   |---|---|
   | first call | `changed: true, deactivated: true`, `is_active=false` |
   | retry after the retire committed | `changed: false, deactivated: true` ‚Äî no error |
   | foreign id | `P0002 Organizational unit not found in your business.` |
   | missing id | `P0002 Organizational unit not found in your business.` (identical) |

   `tests/database/37` gains three assertions for this: the retry still reports
   `deactivated=true`, reports `changed=false`, and both a foreign id and a
   missing id raise the same `P0002`. **Negative control:** restoring the old
   non-idempotent body makes the suite fail at exactly the retry assertion
   (`ERROR: Organizational unit not found in your business.`, exit 3), so the
   test detects the defect it exists for. 17 `ok` assertions, 0 failures, on
   both databases.

Net: the converged database ends **stricter than the historical one for every
column and verb**, and both databases reach an identical posture.

### Verified

| Check | Result |
|---|---|
| `db:37` on pristine full chain | **exit 0** (13 assertions) |
| `db:37` on drift-recovered DB | **exit 0** (13 assertions) |
| Negative control: client assigns `business_id` | **refused** on both |
| Negative control: client writes `is_active` | **denied** on both |
| Authorization matrix (drift-recovered) | owner ‚Üí succeeds; plain staff ‚Üí `Not authorized`; cross-tenant owner ‚Üí `not found in your business`; `anon` EXECUTE = false, `authenticated` = true |
| Full app journey replayed as `authenticated` | dept insert, team insert, announcement publish (`business_id`/`author_id` derived), dept retire, team retire ‚Äî all succeed |

### Planner rule (convergence set 15 ‚Üí 16)

`plan_migration_convergence.py` gains a second derived closure rule: for every
table a reviewed migration revokes privileges on, pull in the `*closure*`
migrations that ALSO revoke on that table. Derived from the tree, not hardcoded.

This is **not** the bare table-name matching CL-35 rejected. That rule
false-positived on `business_branding` because RPC-guard files merely *mention*
it. This rule requires an actual `REVOKE ‚Ä¶ ON TABLE <name>` statement, with a
trailing boundary lookahead so the dynamic
`EXECUTE format('REVOKE ‚Ä¶ ON TABLE public.%I ‚Ä¶')` form does not capture
`public`. Re-derived: `restricted_tables` = exactly
`departments`/`teams`/`announcements`; boundary closure set = exactly the
org-unit closure. Plan re-validated; approval snapshot updated (16 migrations).

### Gate table at CL-28

| Gate | Result | Evidence |
|---|---|---|
| Code | Implemented + committed on `fix/org-unit-write-boundary-convergence` | closure + 3 pages + planner |
| Tests | **Passed** | `db:37` exit 0 on both databases (negative controls included) |
| Security | **Passed** | boundary re-asserted; matrix above; `anon` denied EXECUTE |
| Database | **Passed** (production-equivalent) | identical posture on both databases |
| UX | Not applicable | ‚Äî |
| Persistence | **Passed** | write ‚Üí read of the derived `business_id`/`author_id` verified |
| Deployment | **BLOCKED** | production freeze; no production contact |
| Production | **BLOCKED** | requires CL-12 apply with the corrected **16-set** |
| Documentation | **Passed** | this section |

**Advertising gate: unchanged ‚Äî NO-GO.** CL-12 must apply the corrected
**16-migration set** (CL-35's 15 plus this closure). Both are rehearsal-proven
against production-equivalent databases.

### CL-36 (P2) ‚Äî `tests/database/40_export_runtime_context.sql` could never pass

Found while running the full gate with the DB suites enabled (previously
BLOCKED for a missing `psql`). **Pre-existing, not caused by CL-35:** the suite
fails identically on a pristine full-chain database.

**Root cause.** The fixture creates organizations, businesses and staff, but
never the `auth.users` rows that `data_exports.user_id` references:

```
FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE SET NULL
```

GROUP 5's `INSERT INTO public.data_exports (business_id, user_id, ...)` therefore
dies with

```
ERROR: insert or update on table "data_exports" violates foreign key
       constraint "data_exports_user_id_fkey"
```

at line 231 ‚Äî *before* the assertion it exists for can run. The suite reported
exit 3 for a fixture defect, not a product defect. Every other suite that writes
`auth.users` seeds it explicitly (04, 05, 10‚Äì12, 43); this one did not.

**Fix.** Seed the five fixture identities into `auth.users` before the staff
insert, using the same shape as 04/43.

**Verified.**

| Check | Result |
|---|---|
| before fix, pristine chain | exit 3 ‚Äî FK violation at line 231 |
| after fix, pristine chain | **exit 0, 12 `ok:` assertions** |
| negative control (drop `data_exports_insert`) | **exit 3** ‚Äî `TEST FAIL: data_exports INSERT policy must separately authorize full backups and scoped exports` |
| policy restored | exit 0 again |

The negative control matters: it proves the suite still fails when the export
gate is removed, so repairing the fixture did not weaken the test.

### Local gate ‚Äî full matrix at CL-35/CL-36

`bash scripts/verify-local-ci.sh --all --with-db` ‚Üí **RESULT: PASS ‚Äî every
executed gate passed. 58/58 PASS, 0 FAIL, 0 BLOCKED.**

Previously-blocked gates are now executed rather than skipped: `deno` and
`psql` were absent from the workstation, so `edge functions` and all 34 database
suites reported BLOCKED. With both present the gate runs 58 checks including
`db:30_export_authorization` and `db:40_export_runtime_context`.

Note: `npm i deno` writes `deno` into `package.json`/`package-lock.json`. That
was reverted ‚Äî the binary is installed system-wide instead ‚Äî so the project
manifest is unchanged by this work.


---

## Update 2026-10-21 ‚Äî CL-29 closed; two more boundary defects found by probing

Continuation under the same production freeze. Two of the three findings below
were found only because the review re-derived the boundary from the *grants*
rather than from the migration names ‚Äî the CL-35/CL-28 pattern applied one layer
wider (`comment_attachments`) and one layer deeper (the RPC's own retry
semantics).

### CL-29 (P1) ‚Äî `comment_attachments` carried a residual `UPDATE` privilege

**Same class as CL-28, for a table no allowlist migration names.**
`20261008200000_shadowed_schema_column_repair.sql` grants `SELECT, INSERT, DELETE`
and deliberately omits `UPDATE`. `998_create_all_missing_tables.sql` sorts after
every timestamped migration and issues a blanket
`GRANT ... UPDATE ... ON ALL TABLES`, which puts `UPDATE` back on the full chain
but not on the reviewed convergence set. Measured before the fix ‚Äî the two
databases disagreed on the verb:

| Database | `comment_attachments` UPDATE (`authenticated`) |
|---|---|
| pristine full chain | `true` (residual, from 998) |
| reviewed convergence set | `false` |

**Why it is P1 rather than cosmetic.** `UPDATE` is unreachable today: the table
has read/insert/delete policies and **no update policy**, and no frontend call
site updates it. But a residual table-level grant is exactly the half of a
boundary that a future permissive policy silently completes ‚Äî the same shape
CL-28 closed for `departments`/`teams`/`announcements`. The fix is a single
behaviour-neutral `REVOKE` re-asserted in the closure migration so both
databases converge.

**A wrong first attempt, recorded so it is not repeated.** I also removed
`business_id` from that insert, mirroring the org-unit change. That was wrong:
`comment_attachments` has **no trigger deriving `business_id`**, and its RLS
`WITH CHECK` reads `comment_attachments.business_id` directly. Measured ‚Äî
without it, `new row violates row-level security policy for table
"comment_attachments"`; with it, 1 row. The org-unit tables differ because
`enforce_tenant_insert_ownership()` overwrites those columns for them.
**Same shape is not the same behaviour; verify per table, not per pattern.**
The edit was reverted; only the `REVOKE` was retained.

### CL-30 (P1) ‚Äî `deactivate_org_unit` reported a false failure on retry

Found by exercising the RPC twice, which the existing suite never did.

**Root cause.** The first body filtered the `UPDATE` on
`COALESCE(is_active, true)` and raised
`Organizational unit not found in your business.` when zero rows changed ‚Äî the
*same* message it raises for a foreign id. A retry after a dropped connection,
or a double-tap, therefore reported a **false failure for an action that had
already succeeded**: `Departments.tsx` would show "Failed to delete team" for a
team that was in fact retired.

**Fix.** The tenant boundary no longer depends on that message. The body reads
the row once, scoped by `id AND business_id`, and raises only when that read is
NULL ‚Äî which is exactly the case for a missing row and a foreign row alike, so
the two remain indistinguishable and the cross-tenant oracle stays closed. It
then retires only when currently active and reports `changed: v_updated > 0`.

**Verified on both databases** as the business owner:

| Call | Result |
|---|---|
| first call | `changed: true, deactivated: true`, `is_active=false` |
| retry after the retire committed | `changed: false, deactivated: true` ‚Äî **no error** |
| foreign id | `P0002 Organizational unit not found in your business.` |
| missing id | `P0002 Organizational unit not found in your business.` (identical) |

`tests/database/37` gains three assertions (retry reports `deactivated=true`;
retry reports `changed=false`; foreign and missing ids raise the same `P0002`).
**Negative control:** restoring the old non-idempotent body fails the suite at
exactly the retry assertion (`ERROR: Organizational unit not found in your
business.`, exit 3) ‚Äî the test detects the defect it exists for. 17 `ok`,
0 failures, on both databases.

### Also verified, no change needed

- `anon` holds no `EXECUTE` on `deactivate_org_unit`; plain `staff` is refused
  (`42501 Not authorized`); a cross-tenant owner is refused
  (`P0002 not found in your business`); an unknown `unit_type` is refused
  (`22023`).
- `deactivate_org_unit` is idempotent as a *statement*: applied three times to
  a migrated database, 0 errors each.
- The column-scoped insert boundary is correct and was initially mistaken for a
  defect: `INSERT` on `departments` is `false` **at table level** and granted
  per column (`name, code, color, parent_id, description`). `id`, `business_id`
  and `is_active` are server-managed, so a client fixture naming `id` is
  correctly refused (`permission denied for table departments`). The app's real
  insert shape (no `id`, no `business_id`) succeeds and derives both.

### Gate result at CL-29/CL-30

| Check | Result |
|---|---|
| `bash scripts/verify-local-ci.sh --all --with-db` | **58/58 PASS, 0 FAIL, 0 BLOCKED** (incl. `db:37`) |
| `test_convergence_guards.sh` | **23/23 pass** |
| `avenize:governance :contracts` | **100% (10/10), RELEASE APPROVED, P0-P4=0** |
| `tsc -b --noEmit` | clean |
| Contract manifest regeneration | byte-identical √ó2 (deterministic) |
| CL-29/CL-30 posture, both databases | identical (`UPDATE=false`, `is_active` write `false`, `business_id` insert `false`) |

### CL-33 (P1) re-confirmed ‚Äî GitHub Actions still allocates no runner

Re-measured today from **allocation evidence**, not run conclusions, across the
50 most recent workflow runs:

| Measure | Value |
|---|---|
| runs scanned | 50 |
| jobs | 125 |
| jobs that obtained a runner (`runner_id > 0`) | **0** |
| jobs with zero executed steps | 125 |

Every job reports `runner_id: 0`, `runner_name: ""`, `steps: 0`, completing in
~3‚Äì7 s with `conclusion: failure` ‚Äî failure **before runner allocation**, so the
UI's red is indistinguishable from a real test failure. The billing and
permissions endpoints return `403 Resource not accessible by integration` to the
repository token, so the quota state itself is not readable from here.
**Owner action:** Settings ‚Üí Billing and plans ‚Üí confirm the Actions spending
limit/quota. Local verification (`verify-local-ci.sh`) is the standing
substitute and is what every claim above rests on.

### Boundary posture parity ‚Äî the convergence claim, proven

The whole point of CL-21/CL-35/CL-28/CL-29 is that the two databases must end in
the **same** posture. Verified by dumping the complete ACL surface for every
boundary table on both databases and diffing:

```
TBL announcements       auth:001 anon:000
TBL comment_attachments auth:101 anon:000
TBL data_exports        auth:111 anon:000
TBL departments         auth:000 anon:000
TBL teams               auth:000 anon:000
```

Table-level verbs (`INSERT/UPDATE/DELETE`) are **identical**, and so is the
full **column-level** grant surface for `anon` and `authenticated` ‚Äî the diff of
the two databases' column ACLs is empty:

```
$ diff /tmp/acl.clean.txt /tmp/acl.reh.txt
IDENTICAL ACL POSTURE
```

RLS is enabled on all five tables with identical policy sets:

| Table | RLS | policies | policy commands |
|---|---|---|---|
| `announcements` | on | 5 | `ALL, INSERT, SELECT, UPDATE` |
| `comment_attachments` | on | 3 | `INSERT, DELETE, SELECT` ‚Äî **no UPDATE policy** |
| `data_exports` | on | 3 | `INSERT, SELECT, UPDATE` |
| `departments` | on | 5 | `ALL, SELECT` |
| `teams` | on | 2 | `ALL, SELECT` |

`comment_attachments` having no UPDATE policy is what makes the CL-29 revoke
behaviour-neutral rather than a functional change: the grant was unreachable.

Two further checks on the export helpers, because a second overload is the
`save_meeting_decision` defect shape:

- `can_export_scoped_data` has two overloads ‚Äî `(uuid)` and `(uuid, text)` ‚Äî but
  **neither declares a default** (`pronargdefaults = 0`), so a one-argument call
  matches exactly one candidate. There is no ambiguity, unlike the
  `save_meeting_decision` case where the shorter signature's parameter names were
  a subset of the longer one.
- Both overloads are `EXECUTE`-denied to `anon` and granted to `authenticated`,
  on both databases.

The `storage.objects` export download policy is byte-identical on both
databases and binds current authority rather than a stored one:

```sql
data_exports_storage_read_current_authority  (SELECT)
  bucket_id = 'data-exports'
  AND EXISTS (SELECT 1 FROM data_exports de
              WHERE de.storage_path = objects.name
                AND de.user_id = auth.uid()
                AND de.status = 'completed'
                AND de.business_id IS NOT NULL
                AND (   (de.entity_type = 'all'  AND can_export_business_data(de.business_id))
                     OR (de.entity_type <> 'all' AND can_export_scoped_data(de.business_id, de.entity_type))))
```

That is CL-35's storage half: the policy resolves authority at read time, so a
revoked export no longer remains downloadable.

### Updated release status

**BLOCKED ‚Äî advertising NO-GO.** Unchanged and for an unchanged reason: the
production freeze prevents deployment, so the Deployment and Production gates
remain BLOCKED by definition. The code-side set that would clear them is now
**16 migrations** (CL-35's 15 plus the org-unit/`comment_attachments` closure),
rehearsal-proven against production-equivalent databases.

The single smallest action that moves the needle remains **CL-12** ‚Äî apply the
corrected 16-migration set to production through the authorised change process,
then re-run `scripts/verify-production.sh` and
`scripts/verify_production_columns.py`.

### Push state ‚Äî the closure work is committed but not pushed (credential blocker)

The work in this update is committed but **not pushed**. Ahead of the last
published tip (`e2da02d1`):

| Commit | Content |
|---|---|
| `43aab3a7` | prove boundary-posture parity between the two databases |
| `a335d913` | the closure-ledger ID guard, wired into local CI and `ci.yml` |
| `72b008bb` | record the local-only push state |
| `f81cf4b5` | complete the closure table as an index + guard rule 4 (CL-14 merged into CL-04) |
| `00d4b905` | apply-gate refusal evidence for CL-18a |
| `ca9a4f51` | **CL-37 + CL-38** ‚Äî the verified-payment journey and the two settlement suites that could not execute |
| `21e3c415` | **CL-39** ‚Äî the secret scan stops reporting a false positive |
| `1a27daf2` | ledger entry for CL-39 with its negative control |
| `e49e851e` | mask the literal secret-shaped strings the CL-39 entry quotes |
| `01e94e08` | the final all-workstream local gate matrix |
| `0ea4a3a1` | current push state, release-status addendum and external blockers |
| `ab9ea974` | **CL-41 + CL-42 + CL-43 + CL-44** ‚Äî four production-reachable defects from failed reads (data loss, a misreported security posture, an unactionable error on a read) |

`git push` reports `401 Bad credentials`. Measured directly, so this is not a
remote-URL problem and not a rebase problem:

```
$ gh auth status
  X Failed to log in to github.com using token (GITHUB_TOKEN)
  - The token in GITHUB_TOKEN is invalid.
$ curl -H "Authorization: Bearer $GITHUB_TOKEN" https://api.github.com/user
  401 {"message": "Bad credentials", ...}
```

Refreshing the remote URL with the current token did not help ‚Äî the token value
itself is rejected, not merely missing from the URL. Re-checked at the end of
this session; still 401 (`api=401 repo=401`). Per the tracked pattern, this
clears when the platform injects a refreshed token; retrying the push afterwards
is the only action required. Until then these commits are safe locally on
`fix/org-unit-write-boundary-convergence` (branch tip `ab9ea974`, local gate
**PASS / 0 FAIL / 1 BLOCKED** = deno not installed locally, and vitest
**1606/1606**).

## Update 2026-10-21 ‚Äî CL-37 + CL-38: the money journey, and two suites that could not run

Continuation under the same production freeze (no production contact). Both
items below were found by *running* the payment path against a real database
rather than by reading it ‚Äî the pattern that has found every defect in this
class.

### CL-37 (P1) ‚Äî a customer could be charged and receive no access

**This is the most commercially dangerous defect in the ledger.** It is not one
bug; it is three missing objects, each breaking a different stage of the single
journey that turns a payment into access:

| Stage | Object the code writes | Error | Effect |
|---|---|---|---|
| settle | `payments.idempotency_key` | `42703 undefined_column` | settlement aborts; **no ledger row** |
| reconcile | `public.record_financial_audit(...)` | `42883 undefined_function` | reconciliation aborts |
| activate | `business_entitlements.feature` | `23502 not_null_violation` | activation aborts; **no entitlement** |

Each is individually easy to mistake for "a missing column, low severity". Read
together, the customer is charged by Paystack, the ledger records nothing, and
the entitlement never activates ‚Äî they paid and received no access, with no
error shown to them. That is the outcome this item exists to close.

**Why the pieces passed but the journey did not.** `45`/`46` assert the
individual closures; each passed while the *seam* between settle ‚Üí activate
stayed broken. The new `tests/database/47` therefore drives the real service-role
path (`settle_verified_paystack_payment` ‚Üí sync trigger ‚Üí entitlement) and
asserts the three stages together, plus idempotent replay.

**Closures** (all `zzzz‚Ä¶`-prefixed so they apply after the blanket grants and
after `998`):

- `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_entitlement_plan_level_insert_closure.sql`
  ‚Äî drops `NOT NULL` from `business_entitlements.feature`. `feature` is
  vestigial: `UNIQUE(business_id)` means one row per business and no writer sets
  a per-feature value, so the constraint only ever blocked plan-level inserts.
- `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_payments_ledger_column_closure.sql` ‚Äî
  adds `payments.idempotency_key` (and the `provider_payment_id`/`amount_cents`
  columns the settlement functions read), with a unique index so replay is
  idempotent at the database, not just in application logic.
- `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_financial_audit_sink_definition.sql` ‚Äî
  defines `public.record_financial_audit(...)`, which no migration had ever
  created. A prior session had hardened its `REVOKE`, guarding a function that
  did not exist. It writes to `public.avenize_audit_events` and is granted to
  `service_role` only.

**Verified** (fresh `postgres:15`, full chain **484/484**):

| Check | Result |
|---|---|
| `db:47` positive control | PASS ‚Äî settles, activates `starter`, replays idempotently |
| `db:47` negative control (pre-closure DB) | FAIL exit 3 at `23502` on `business_entitlements.feature` |
| settlement result | `{"status":"settled", ...}` |
| entitlement after settlement | `plan=starter`, `features` populated |
| replay | `{"status":"already_settled"}`, `payments` rows **1** (not 2) |
| `record_financial_audit` ACL | `anon=false authenticated=false service_role=true` |
| privileged-exposure re-audit | 978 REVOKE/GRANT statements resolved, **0 leaks** |

### CL-38 (P1) ‚Äî two settlement suites used an invalid `$` delimiter

`tests/database/07_paystack_atomic_settlement.sql` and
`42_paddle_atomic_settlement.sql` used a **bare `$`** as a dollar-quote
delimiter (`language plpgsql as $ ‚Ä¶ $;`). PostgreSQL only accepts `$$` or
`$tag$`; a lone `$` is a syntax error at the `$`.

**Why it mattered.** Both files are wired into `ci.yml` and
`avenize-chain-verification.yml`, so they were reported as red ‚Äî but they never
*executed* an assertion. A genuine settlement regression in those suites would
have been indistinguishable from the parse error. The earlier reading of these
files as "BROKEN" was accurate; the cause was the delimiter, not the SQL.

**Fix.** Eight delimiters repaired to `$$` (6 in `07`, 2 in `42`), each
asserted against the exact expected line before editing. After the repair both
suites execute and **PASS** on the fresh chain.

### Verification environment (this session)

`tsc` 0 ¬∑ unit **1592/1592** (179 files) ¬∑ lint exit 0 (warnings only, all
pre-existing) ¬∑ schema drift OK (258 tables / 26 RPCs / 5 buckets) ¬∑ design
constitution PASS ¬∑ pricing constitution PASS ¬∑ `ux.no_dead_ui` PASS ¬∑
edge functions **36/36** (`deno check`) + 21 edge unit tests PASS ¬∑
DB suite **18/18** ¬∑ migrations **484/484** ¬∑ UX gate **66/66** in chromium
**and** Mobile Safari.

Two environment defects were cleared so the gates could report truthfully:
`webkit` system libraries (`sudo npx playwright install-deps webkit`) ‚Äî without
them all 33 Mobile Safari tests failed in 2 ms with
`Host system is missing dependencies`, which reads as a product failure and is
not one; and `deno` (installed from the official release), without which the
edge-function gate reports BLOCKED rather than PASS.

### CL-39 (P2) ‚Äî the secret scanner reported BLOCKED on a false positive

Security control 2 ("Purge Git secrets") had been **BLOCKED** since it was
written, so a control whose whole purpose is detecting a leaked credential
reported nothing a reader could act on.

**The match.** `AKIA` + `TYCACAMLQCQAUEBR` inside
`public/tesseract/tesseract-core-lstm.wasm.js`. Measured: it sits at offset
598046 of a 3.9 MB emscripten WASM shim, surrounded by base64-encoded bytecode
(`...DCgCfCIUKAIARQRA...`). It is machine code that happens to satisfy
`AKIA[0-9A-Z]{16}` ‚Äî not an AWS access key. A 3.9 MB blob necessarily contains
many 20-character substrings; `AKIA` is simply the first one this pattern
anchors on.

**Why it was BLOCKED rather than FAIL.** The control conflated two different
claims: "first-party code contains a secret" (a finding) and "the repository
history has been purged of secrets" (which needs history access this
environment does not have). Only the second is genuinely unprovable here, so
the honest verdict was never BLOCKED ‚Äî it was WARN with a precise statement of
what was and was not established.

**Fix.** The scan now separates first-party files from vendored binary assets
(`public/tesseract/`). Nothing is exempted from scanning: a first-party hit
still returns **FAIL** and names the file; vendored hits are still listed so a
genuine credential in one is visible for rotation. Only the verdict changes ‚Äî
from BLOCKED (which proves nothing) to WARN that states exactly what was
checked.

**Negative-tested.** Placing the AWS published placeholder key (`AKIA` +
`IOSFODNN7EXAMPLE`) in a new `src/` file makes control 2 return **FAIL** with
`src/__secret_probe__.ts` named; removing the file returns it to WARN. A
control that cannot fail is not a control, so this was verified rather than
assumed.

### Final local gate matrix ‚Äî all workstreams, one run

Measured after every fix above was committed (branch tip `e49e851e`), with the
environment restored to full capability (the earlier `edge functions` BLOCKED
and 33 Mobile-Safari failures were a reset environment, not the product: the
sandbox restart removed `deno`, `psql` and the webkit system libraries).

| Check | Result |
|---|---|
| `bash scripts/verify-local-ci.sh --all --with-db` | **62 PASS, 0 FAIL, 0 BLOCKED** |
| `tsc -b --noEmit` | clean |
| lint | exit 0 (warnings only, all pre-existing) |
| unit tests | **1592 passed** (179 files) |
| migrations apply (fresh `postgres:15`) | **484/484** |
| DB / RLS / authorization suites | 18 files, all PASS |
| `db:47` verified-payment journey | PASS ‚Äî `verified payment settles, activates entitlement, and replays idempotently` |
| edge functions | **36/36** type-check + **21** unit tests PASS |
| UX gate | **66 passed** in chromium **and** Mobile Safari |
| governance contracts | **100% (10/10), RELEASE APPROVED, P0‚ÄìP4 = 0** |
| `avenize:security-audit` | 12 PASS, 8 WARN, **0 FAIL**, **0 BLOCKED** (was 11 PASS + 1 BLOCKED) |
| infrastructure security | PASS |
| closure-ledger ID integrity | PASS (40 rows, 22 IDs) |

The `security-audit` WARNs are the honest "presence of a primitive is not proof
of universal enforcement" statements (RLS coverage, per-route auth, field
tampering, throttling, bot protection, input validation). They are correct as
written: each names what would close it. None is a known defect.

file returns it to WARN. A control that cannot fail is not a control, so this
was verified rather than assumed.

### Final local gate matrix ‚Äî all workstreams, one run

Measured after every fix above was committed (branch tip `e49e851e`), with the
environment restored to full capability (the earlier `edge functions` BLOCKED
and 33 Mobile-Safari failures were a reset environment, not the product: the
sandbox restart removed `deno`, `psql` and the webkit system libraries).

| Check | Result |
|---|---|
| `bash scripts/verify-local-ci.sh --all --with-db` | **62 PASS, 0 FAIL, 0 BLOCKED** |
| `tsc -b --noEmit` | clean |
| lint | exit 0 (warnings only, all pre-existing) |
| unit tests | **1592 passed** (179 files) |
| migrations apply (fresh `postgres:15`) | **484/484** |
| DB / RLS / authorization suites | 18 files, all PASS |
| `db:47` verified-payment journey | PASS ‚Äî `verified payment settles, activates entitlement, and replays idempotently` |
| edge functions | **36/36** type-check + **21** unit tests PASS |
| UX gate | **66 passed** in chromium **and** Mobile Safari |
| governance contracts | **100% (10/10), RELEASE APPROVED, P0‚ÄìP4 = 0** |
| `avenize:security-audit` | 12 PASS, 8 WARN, **0 FAIL**, **0 BLOCKED** (was 11 PASS + 1 BLOCKED) |
| infrastructure security | PASS |
| closure-ledger ID integrity | PASS (40 rows, 22 IDs) |

The `security-audit` WARNs are the honest "presence of a primitive is not proof
of universal enforcement" statements (RLS coverage, per-route auth, field
tampering, throttling, bot protection, input validation). They are correct as
written: each names what would close it. None is a known defect.

### CL-40 (P0) ‚Äî production payment-safety: is live actually affected?

CL-37 was reported as "a customer could be charged and receive no access". The
owner correctly corrected the framing: that is a statement about the *previous
schema's failure mode*, not about production. This entry replaces the inference
with evidence, using read-only methods only (freeze respected, no production
writes, no service-role credential).

**Method.** Two read-only instruments, both usable without production
credentials:

1. `scripts/verify-production.sh` self-calibrates the publishable URL + key
   from the deployed bundle. It reported **43 PASS / 2 FAIL** ‚Äî the 2 FAILs are
   `Database/RPC` (15 missing objects, 1 signature drift) and `Database columns`
   (16 drifted columns).
2. **PostgREST resolves selected columns BEFORE applying RLS.** Probing
   `?select=<col>` therefore distinguishes "column absent" (`400`,
   `column ... does not exist`) from "column present" (`401 permission denied`,
   or `200`). Verified against a control: `payments.idempotency_key` ‚Üí `401`
   (present); `payments.definitely_not_a_real_column_xyz` ‚Üí `400` (absent).
   This gives column-level schema truth with no write access.

**Finding 1 ‚Äî the deployed webhook is NOT the version that calls the missing
RPC.** `settle_verified_paystack_payment` is genuinely missing live
(confirmed in the contract report). But the code that calls it
(`194d865e`, "route signed Paystack webhook through atomic settlement RPC") is
**not on `origin/main`**. `origin/main`'s `paystack-webhook` settles inline:
claim the ledger row, upsert `business_subscriptions`, insert
`subscription_payments` and the `payments` accounting row. The entitlement is
then activated by the `sync_entitlement_from_subscription` trigger.

**Finding 2 ‚Äî the deployed version was identified by an observable
fingerprint, not by assumption.** `194d865e` also added a payload size guard
that runs *before* the signature check (HEAD returns `413` for an oversized
body; the legacy version has no such guard and returns `401`). Posting a
300 000-byte body with a bogus signature returned **`401 {"error":"Invalid
signature"}`** ‚Äî so the live function is the legacy inline version, not the
atomic one.

**Finding 3 ‚Äî every column the legacy path writes exists live.** Probed via the
PostgREST method above: all of `payment_transactions` (11/11),
`business_subscriptions` (14/14), `subscription_payments` (9/9) and `payments`
(16/16) resolve as present. `get_plan_features` and `plan_price_cents` also
resolve (probed with their real parameter names ‚Äî the empty-body probe returns
`PGRST202` for any parameterised function and cannot show absence).

**Conclusion.** The CL-37 vulnerability is a real property of the *repository*
and of the atomic path ‚Äî it is **not** a confirmed production incident. On the
evidence available, the deployed webhook's write path is schema-complete and
the entitlement sync trigger exists.

**What this does NOT establish (stated plainly, not glossed):**

- Whether real Paystack transactions have actually settled successfully. That
  needs the ledger contents, which RLS denies to the publishable key. It needs
  either `SUPABASE_DB_URL` or the Paystack dashboard.
- Whether any customer has been charged without entitlement. **No affected
  customer is identified, and none is cleared.** Absence of a proven failure
  mode is not proof of success.
- Whether the `sync_entitlement_from_subscription` trigger is *attached* live
  (the function exists; a function without its trigger is exactly the CL-37
  shape). This is the one remaining production-verification gap and it is not
  resolvable read-only from here.

**Recommended next step (owner-authorised).** A single read-only query against
production settles the whole question:

```sql
select count(*) filter (where status = 'success')                        as settled,
       count(*) filter (where status = 'success'
                          and business_id not in
                              (select business_id from business_entitlements)) as charged_without_entitlement
from payment_transactions;
```

Non-zero `charged_without_entitlement` = a real incident, and CL-37 becomes an
incident with named remediation rather than a vulnerability. Zero = the
vulnerability never materialised in production.

**Status: IMPLEMENTED, TESTED (read-only), NOT PRODUCTION VERIFIED** ‚Äî the
residual is a credential-gated read, not code.

#### CL-40 addendum ‚Äî the missing-object count corrected, and one drift is not an absence

The session's fresh `verify-production.sh` run reports **15 missing + 1
signature drift**, where the earlier ledger recorded **8 missing**. The count
did not "grow" in production; it grew because the *local branch* grew. Split by
which migration defines each object (is that commit an ancestor of
`origin/main`?):

- **7 objects are defined on `main` and missing live** ‚Äî genuine production
  drift: `comment_attachments`, `demand_funnel`, `my_security_events`,
  `reconcile_email_campaign`, `record_announcement_view`,
  `record_business_capture`, `staff_hr_sensitive`.
- **8 objects are defined only on this local branch** ‚Äî not production drift at
  all; they cannot be "missing" from a database that was never meant to have
  them yet: `apply_verified_paddle_lifecycle`, `can_export_business_data`,
  `can_export_scoped_data`, `deactivate_org_unit`, `post_goods_receipt`,
  `save_draft_purchase_order`, `settle_verified_paddle_subscription`,
  `settle_verified_paystack_payment`.

**One of the 7 is misclassified by the verifier.** `demand_funnel` is reported
as missing, but it is **present live under a different signature**. The
discriminator is the ACL check:

- `POST /rpc/demand_funnel` with `{}` ‚Üí **`42501 permission denied for function
  demand_funnel`** ‚Äî PostgreSQL resolved the name and then denied the caller,
  so an overload exists.
- The same call with `{"p_business": ...}` (or the full 3-arg form) ‚Üí
  `PGRST202 no matches were found in the schema cache` ‚Äî the *signature* the
  frontend uses is absent.

Control: a bogus name (`totally_bogus_fn_xyz_control`) returns `PGRST202`, so
the empty-body probe does distinguish the two. Confirmed on all six:

| Object | Live state |
|---|---|
| `demand_funnel` | **exists ‚Äî signature drift** (not absence) |
| `my_security_events` | absent |
| `record_announcement_view` | absent |
| `staff_hr_sensitive` | absent |
| `record_business_capture` | absent |
| `reconcile_email_campaign` | absent |

**Consequence for the ledger.** The verifier's `missing` bucket conflates
"absent" with "present under another signature", so `save_meeting_decision` is
not the only drift case ‚Äî `demand_funnel` is a second, and it is *on `main`*.
A frontend call to `demand_funnel` today returns `PGRST202` and `demand.ts`
degrades to `null` (it logs and returns `null`), so the demand funnel silently
renders empty rather than erroring. That is a real, low-severity production
defect on `main`, distinct from the missing-migration drift, and it is
**fixable without the production apply**: the frontend must call the live
signature, or a forward migration must converge the signatures.

**Corrected CL-12 numbers: 7 objects genuinely missing live (6 absent + 1
signature drift), plus 16 drifted columns.** The earlier "8 objects" figure was
counting a different set and should not be reused.

---

### CL-41 ‚Äî Profile save erases `date_of_birth` and `emergency_contact` when the HR read fails (P1, IMPLEMENTED + TESTED, not deployed)

**Problem.** On `/app/profile`, pressing **Save changes** writes NULL over the
member's stored date of birth and emergency contact whenever the HR read has not
succeeded. The member sees "Profile updated successfully."

**Root cause ‚Äî a read/write asymmetry with no guard.**
- Those two columns are **not** in the readable `staff` row: the
  `authenticated` role holds no column-level SELECT on them
  (`zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` revokes it and
  exposes only the two RPCs).
- So the form loads them from `staff_hr_sensitive()`, into state that starts
  **empty** (`useState('')`).
- The load destructured only `{ data }` and ignored `error`. With the RPC
  unavailable, the fields stay empty and nothing reports a problem.
- The save handler then wrote them **unconditionally**:
  `date_of_birth: dateOfBirth || null`, `emergency_contact: emergencyContact || null`.
  Empty state ‚Üí `null` ‚Üí the stored value is gone.

**Measured, not inferred.**
- `POST /rest/v1/rpc/staff_hr_sensitive {"p_staff_id": "..."}` ‚Üí
  `PGRST202 no matches were found in the schema cache`. The function is **absent
  live**, so the read always fails in production.
- The six columns the save writes directly (`date_of_birth`,
  `emergency_contact`, `pronouns`, `bio`, `hobbies`, `location`) all resolve
  **present** live (`http=401`, i.e. PostgREST resolved the column before RLS
  denied the row) ‚Äî so the write is accepted and does overwrite.
- The **deployed** bundle contains the defect verbatim. In
  `assets/Profile-Bah9b9VZ.js`:
  - load: `.then(({data:t})=>{...k(n?.date_of_birth||``),R(n?.emergency_contact||``)})`
    ‚Äî `error` is never destructured;
  - save: `.update({...,date_of_birth:O||null,...,emergency_contact:L||null})`
    ‚Äî unconditional.
- `staff_hr_sensitive` is called by the deployed bundle (found in
  `assets/Profile-Bah9b9VZ.js`), so this is a reachable production path, not
  latent code.

**Severity: P1.** Silent, irreversible loss of a member's personal data through
an ordinary action, on the live site. It is not P0: no cross-tenant exposure and
no privilege change; the blast radius is the acting member's own two fields.

**Fix (`src/pages/Profile.tsx`).**
1. Track the read outcome (`hrLoaded`, `hrLoadFailed`); inspect `error` instead
   of destructuring only `data`.
2. Submit the HR columns **only when the read succeeded** ‚Äî the empty state is
   then never written back.
3. Disable both inputs and show an honest notice when the read failed, so the
   user is told rather than silently losing data.

This is the fail-safe direction: an unread field is **omitted**, never written.
The user's other profile fields still save normally.

**Regression coverage.** `tests/frontend/lib/profileHrFieldSafety.test.ts` (6
tests) locks both halves. **Negative-tested:** reintroducing the unconditional
write fails the suite (1/6); reintroducing the `{ data }`-only load fails it
(2/6); restoring the fix passes 6/6. `tsc -b` clean.

**State: IMPLEMENTED ‚Üí TESTED. NOT MERGED, NOT DEPLOYED, NOT PRODUCTION
VERIFIED.** The fix is on the local branch only. Until it ships, the live defect
remains ‚Äî production still erases these fields on save.

**Relationship to CL-12.** Applying the migration chain (which creates
`staff_hr_sensitive`) also removes the trigger, but it does **not** remove the
defect: the load would still ignore an error, and any future RPC failure would
reintroduce the same silent wipe. The client guard is required independently of
the apply.

---

### CL-42 ‚Äî Security panel reported a read failure as "No sign-in activity recorded yet" (P2, IMPLEMENTED + TESTED, not deployed)

**Problem.** `/app/settings` ‚Üí Security & Privacy shows the sign-in activity
list. With `my_security_events` **absent live** (PGRST202, measured), the fetch
swallowed the error and returned `[]`, and the panel rendered
*"No sign-in activity recorded yet / Events appear here after your next
sign-in."* The panel made a claim about the account's security history from a
failure to read it.

**Severity: P2.** No data is lost or exposed, and no access is granted ‚Äî but a
security surface that reports "nothing happened" when it could not read the log
misrepresents the account's posture to the person best placed to notice
anomalies. It is a trust defect, not a control failure.

**Fix.** `fetchMySecurityEvents` now returns
`{ events, unavailable }`; the panel renders an explicit
*"Sign-in activity could not be loaded ‚Äî this does not mean there has been no
activity"* state when the read failed, and keeps the "no activity" wording only
for a genuinely empty result. Reached via the deployed bundle
(`assets/SecuritySettings-CZd4lgSV.js` calls `my_security_events`).

**Coverage.** `tests/frontend/lib/securityActivityHonesty.test.ts` (4 tests).
`tsc -b` clean; `sessionLifecycle.test.ts` still 22/22.

**State: IMPLEMENTED ‚Üí TESTED. NOT MERGED, NOT DEPLOYED.**

---

### CL-43 ‚Äî Reading an announcement raised an unactionable error (P2, IMPLEMENTED + TESTED, not deployed)

**Problem.** In `/app/announcements`, opening an unread announcement calls
`record_announcement_view`. That function is **absent live** (PGRST202,
measured). The handler `throw`-ed and showed a blocking
`alert("That could not be marked as read ‚Äî please try again.")`, then reloaded
the list ‚Äî which restored the unread ring, so every later click raised the same
error with no way for the user to resolve it.

**Severity: P2.** The announcement itself is readable; the defect is a
persistent, unresolvable error raised by an ordinary read.

**Fix.** View counting is telemetry. The handler now advances local read state
immediately (the ring clears), calls the RPC best-effort, and logs a warning on
failure instead of alerting. Reached via the deployed bundle
(`assets/Announcements-D9JtE_l-.js` calls `record_announcement_view`).

**Coverage.** `tests/frontend/lib/announcementViewTelemetry.test.ts` (4 tests).
**Negative-tested:** restoring the `throw` + `alert` shape fails all 4;
restoring the fix passes 4/4.

**State: IMPLEMENTED ‚Üí TESTED. NOT MERGED, NOT DEPLOYED.**

---

### CL-44 ‚Äî `demand_funnel` live is a stale ZERO-ARG overload; the canonical is 3-arg (P2, IMPLEMENTED, apply blocked)

**Corrected finding (2026-10-16).** The earlier entry said the function "exists
live under a different signature" and that its parameter names were
unrecoverable. Re-measured against live with controls, the signature is
recoverable and the earlier reading was half right ‚Äî it led to the wrong
conclusion:

| call | live result |
| --- | --- |
| `demand_funnel()` | `42501 permission denied` ‚Üí an overload EXISTS |
| `demand_funnel(p_business)` | `PGRST202 no matches` |
| `demand_funnel(p_business, p_from, p_to)` | `PGRST202 no matches` |
| control: known-present rpc, zero-arg | `PGRST202` (it requires args) |
| control: known-absent rpc, zero-arg | `PGRST202` |

The canonical definition here is 3-arg with `p_business` REQUIRED. A function
with a required parameter cannot be called with zero arguments, so if the
canonical existed live, the zero-arg probe would be `PGRST202` and the
`{p_business}` probe `42501`. The measurements are the exact opposite. Live
holds an older function that accepts zero arguments and does **not** accept
`p_business` ‚Äî a stale overload, not a renamed canonical.

**Impact.** `src/lib/demand.ts` calls `{ p_business }` ‚Üí `PGRST202` ‚Üí the demand
funnel renders empty. Degrades to `null`, no crash (P2).

**Fix (IMPLEMENTED).**
`zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_demand_funnel_overload_reconciliation.sql`
drops the stale overload(s) while preserving the canonical, then ASSERTS the
canonical survived so it can never leave the database without the function. It
enumerates overloads and excludes the canonical identity signature, so the
canonical can never be the thing dropped; it is idempotent.

Two bugs in the first draft were caught by its own assertion before shipping ‚Äî
worth recording, because both are the kind that silently delete data:
- it compared `pg_get_function_identity_arguments()`, which includes parameter
  NAMES (`p_business uuid, ‚Ä¶`), against a types-only string, so it never matched
  the canonical and dropped it. Fixed to `oidvectortypes(p.proargtypes)`.
- the safety `raise exception` is what surfaced that: the transaction aborted
  and the canonical was preserved. Without the assertion the migration would
  have deleted the only implementation on any database where the canonical had
  different parameter names.

Verified on postgres:15 with the live shape simulated (stale zero-arg beside the
canonical): drops exactly the zero-arg; re-apply is a no-op (still 1 overload);
with the canonical absent it RAISES and drops nothing. The contract manifest is
unchanged (the dynamic DROP is correctly not treated as a declaration).

**Still not fixed end-to-end.** The reconciliation must be applied to the live
database, which is blocked on `SUPABASE_DB_URL` (see CL-12). Until then the
funnel stays empty live. **CL-12's "missing" count now reads correctly: this
object is a signature mismatch, not an absent object.**

## Update 2026-10-21 (later) ‚Äî CL-41..CL-44: four production-reachable defects from a failed read

Production freeze respected: no production write, no migration applied, no
deploy. Every live claim below is a read-only probe or a reading of the deployed
bundle. Live baseline is unchanged (`index-CEYPXjZy.js`).

### The shared shape

All four are the same failure mode seen from different angles: **the code treats
"could not read" as "read, and the answer is empty."** Three of them are then
reachable through ordinary use of the deployed app, because the RPCs they depend
on are absent live (`PGRST202`) while the tables they write to are present.

**CL-41** (P1) ‚Äî saving the profile **erases** date of birth and emergency
contact. The HR fields load from an absent RPC into empty state; save writes
them unconditionally. *IMPLEMENTED + TESTED.*

**CL-42** (P2) ‚Äî the security panel says "No sign-in activity recorded yet"
when it could not read the log. The fetch returned `[]` on error; the panel read
that as an empty history. *IMPLEMENTED + TESTED.*

**CL-43** (P2) ‚Äî opening an announcement raises an error the user cannot
resolve, repeatedly. The view-count RPC is absent; the handler threw and
alerted, then reloaded the list, which restored the unread ring.
*IMPLEMENTED + TESTED.*

**CL-44** (P2) ‚Äî the demand funnel renders empty though the function exists:
`demand_funnel` is live under a **different signature**. *DIAGNOSED.*

### Why CL-41 is P1 and not P0

It destroys data, silently, through an ordinary action ‚Äî but the blast radius is
the acting member's own two fields. No cross-tenant exposure, no privilege
change, no financial effect. P0 is reserved for those.

### What was verified, and how

- `staff_hr_sensitive` ‚Üí `PGRST202` with the real parameter name (absent).
  `my_security_events` ‚Üí `PGRST202`. `record_announcement_view` ‚Üí `PGRST202`.
  Controls confirm the discriminator: `get_plan_features` ‚Üí `ok`,
  `totally_bogus_fn_xyz` ‚Üí `PGRST202`.
- The columns CL-41 writes (`date_of_birth`, `emergency_contact`, `pronouns`,
  `bio`, `hobbies`, `location`) all resolve live (`http=401`, i.e. PostgREST
  resolved the column before RLS denied the row) ‚Äî the write is accepted and
  does overwrite.
- The **deployed** bundle contains CL-41 verbatim: `Profile-Bah9b9VZ.js` loads
  with `.then(({data:t})=>‚Ä¶)` (no `error`) and saves
  `.update({‚Ä¶,date_of_birth:O||null,‚Ä¶})`. CL-42 and CL-43 are likewise reached
  from `SecuritySettings-CZd4lgSV.js` and `Announcements-D9JtE_l-.js`. So all
  three are live paths, not latent code.

### Evidence

`vitest run` **1606/1606** (182 files); `tsc -b` 0; `verify-local-ci.sh` PASS
(1 BLOCKED = deno absent locally, correctly not PASS); the silent-catch gate
OK (8 reviewed exceptions); the a11y gate PASS. Every fix was negative-tested:
reintroducing each defect fails the suite that locks it (CL-41 1/6 and 2/6,
CL-43 4/4), and restoring the fix passes.

### Not done, and why

- **CL-41/42/43 are not deployed.** The production freeze is active and the
  GitHub token is returning `401` (see the push-state section). They are
  committed locally at `ab9ea974`. **The live defects remain until they ship.**
- **CL-44 is not fixed.** Choosing between pointing the frontend at the live
  signature and converging it with a forward migration needs the live
  parameter names, which are not recoverable read-only; guessing risks breaking
  the call in the other direction.
- **CL-12 is unchanged in substance.** The apply still needs `SUPABASE_DB_URL`.
  Its count is now stated precisely: **6 objects absent + 1 signature mismatch
  (`demand_funnel`) + 16 drifted columns.** Applying the chain resolves CL-12
  *and* removes the trigger for CL-41/42/43 ‚Äî but not the defects themselves,
  because a client that ignores a read error will misbehave the next time an
  RPC is unavailable. The client guards are required independently.

### CL-45 (P1) — the `copilot_messages` confidentiality fix cannot be certified by the evidence recorded for it

**Update 2026-10-22 — the negative control is now EXECUTED, not just described.**
The suite carried a comment saying "restoring the wide policy makes GROUP 1/2/4/5
fail" without ever performing the restore, so the claim was unverified. Ran it as
a three-way cycle on a fresh `postgres:15` chain (fixture policy names taken from
`pg_policies`, not guessed):

| step | action | `db:43` |
|---|---|---|
| 1 | canonical chain, `copilot_messages_recipient_select` = `user_id = auth.uid()` | **PASS** |
| 2 | `CREATE POLICY copilot_messages_business_select ... USING (business_id IN (SELECT business_id FROM get_current_staff()))` | **FAIL** |
| 3 | `DROP POLICY copilot_messages_business_select` | **PASS** |

So the suite **does** discriminate the fixed state from the broken one, and the
earlier comment is now backed by an observed run. This closes the *local*
half of CL-45.

**What remains open, and why the item is not CLOSED.** The local suite proves the
policy definition is correct. It does **not** prove the policy is the one
*deployed* in production, and it cannot: read-only, the anon probe returns `42501`
both with the fix and with the defect, because the grant denies before the policy
is consulted. The only read-only route to live evidence would be an authenticated
cross-user read against the live project with two real test identities — which
requires credentials this environment does not have, and which the production
freeze forbids writing to. The item stays **IMPLEMENTED + TESTED locally, live
status UNVERIFIABLE read-only** until the migration chain is applied (CL-12) and
the probe is repeated with an authenticated session.

The owner named `copilot_messages` confidentiality explicitly, so it must be
verifiable rather than asserted. The recorded evidence is why it was not:
**the probe that was used cannot distinguish the fixed state from the broken one.**

#### What the fix is, and that it works

`zzzzzzzzzzzzzzzzzzzzzzzzz_copilot_message_read_confidentiality.sql` retires the
business-wide read policy on `copilot_messages` and replaces it with a
recipient-scoped one:

```sql
CREATE POLICY copilot_messages_recipient_select ON public.copilot_messages
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());
```

`tests/database/43_copilot_read_confidentiality.sql` exercises it with three
members of one business (owner, peer, manager) and **6/6 assertions pass**:

```
ok: the author reads their own copilot conversation
ok: a colleague cannot read another member's copilot conversation
ok: a colleague still reads their own copilot conversation
ok: the Ask Avenize history query returns the caller's own rows
ok: an owner cannot read a colleague's private copilot conversation
ok: an uninvolved member sees no other member's copilot conversation
```

**Negative control ‚Äî the reason the suite is trustworthy.** Restoring the
business-wide policy and re-running fails at the second assertion:

```
ok:    the author reads their own copilot conversation
ERROR: TEST FAIL: a colleague cannot read another member's copilot conversation
       -- expected true, got f
```

So the fix is real and the test detects its absence. That part is solid.

**And it runs in the project's own gate, not only by hand.** `db:43` is wired
into `scripts/verify-local-ci.sh`, and a full `--with-db` run (fresh
`postgres:15`, real `psql`) reports it PASS with all six assertions in the
artifact log:

```
$ bash scripts/verify-local-ci.sh --with-db
PASS  db:43_copilot_read_confidentiality  (db-43_copilot_read_confidentiality.log)
$ grep -c 'ok:' .artifacts/local-ci/db-43_copilot_read_confidentiality.log
6
```

Overall that run is **60 PASS / 0 FAIL / 1 BLOCKED** (the BLOCKED entry is
`deno` not being installed locally ‚Äî correctly reported as BLOCKED, not PASS).

#### Why the recorded live evidence proves nothing

The ledger recorded this item as verified because *"anon read is DENIED live
(`42501 permission denied`)"*. That reading is not about the policy at all.
Measured on postgres:15, with the **defect deliberately restored**:

```
SET ROLE anon; SELECT count(*) FROM public.copilot_messages;
ERROR: permission denied for table copilot_messages
```

It returns `42501` **with the defect present**. The cause is the privilege
layer, not the policy layer:

```
has_table_privilege('authenticated','public.copilot_messages','SELECT') = t
has_table_privilege('anon',          'public.copilot_messages','SELECT') = f
```

`anon` holds no grant, so Postgres refuses the statement before any policy is
consulted. The probe returns the same answer whether the confidentiality policy
is in force or not ‚Äî it certifies the **grant**, and the grant was never the
defect.

The role that actually matters is `authenticated`: it holds `SELECT` (from the
998 blanket grant) and is gated by **the policy alone**. That is the role whose
behaviour the fix changes, and it is the one the recorded probe did not test.

#### The structural reason this happened

A row-level policy is not a database object in the sense the verifiers
understand. `verify_production_contract.py` and `verify_production_columns.py`
probe objects and columns; both contain **zero** references to policies, RLS or
`pg_policy` (grep-verified). Nothing in the live toolchain can observe a policy,
and no RPC exposes one ‚Äî the only migrations that reference `pg_policy` are the
migrations themselves. So a policy-only change is **invisible to every live
check the project has.**

That is the finding, and it generalises: every other `*_read_confidentiality`
and `*_tenant_guard` migration in this repository is in the same position.

#### Status, stated precisely

- **Implemented:** yes, in the chain, with a self-asserting guard that fails the
  migration if a business-wide read policy survives.
- **Tested:** yes ‚Äî `db:43` 6/6, with a negative control.
- **Deployed:** the file is part of the chain, so it ships with the CL-12 apply.
- **Production verified: NO ‚Äî unverifiable read-only.** No credential-free probe
  can read a policy. The `authenticated` role cannot be assumed in a probe
  without a real JWT for a member of a real business, and even then the result
  would be indistinguishable from a legitimate empty read.

#### What would make it verifiable

1. A **SECURITY DEFINER RPC that reports policy posture** ‚Äî e.g. returns, for a
   named table, whether a business-wide `SELECT` policy exists ‚Äî gated to the
   service role or a Riverways admin. This is the only read-only way to observe
   a policy, and it would make every `*_read_confidentiality` item verifiable
   rather than asserted. Recommended, and it is a small, bounded addition.
2. Or a **post-apply assertion** in the CL-12 apply procedure: run `db:43`
   against production immediately after the chain applies, where the
   `authenticated` role is available with a real member JWT. That verifies this
   item at apply time rather than continuously.

Until one of those exists, this item stays **P1 / not production-verified**, and
the advertising gate keeps its NO-GO on it. Recording it as closed on the anon
probe would be exactly the false-green the mandate forbids.

### Release status ‚Äî unchanged: **BLOCKED** (advertising **NO-GO**)

This pass found and fixed real production defects; it did not unblock the
release. The hard blockers are unchanged and all are external or policy:

1. **`SUPABASE_DB_URL`** ‚Äî to apply the reviewed migration set (CL-12). This
   also clears CL-41/42/43's *trigger* (the absent RPCs), though not the client
   guards, which are required independently.
2. **A valid `GITHUB_TOKEN`** ‚Äî to push and merge the local commits. The token
   returns `401` (`api=401 repo=401`), so nothing in this pass is merged.
3. **CL-45 (P1)** ‚Äî the `copilot_messages` confidentiality fix has **no
   discriminating live evidence**. It is implemented and tested (in-gate, 6/6,
   with a negative control), but no credential-free probe can read a policy, so
   its production posture is unverifiable read-only. Verifying it needs either a
   service-role policy-posture RPC or a post-apply assertion with a real member
   JWT. Until then it is not production-verified and the gate keeps its NO-GO.

Production writes are prohibited under the current freeze, so even with the
credential the apply is a user-authorised step, not an autonomous one.

### Final local gate matrix for this pass

`bash scripts/verify-local-ci.sh --with-db` (fresh `postgres:15`, real `psql`):
**60 PASS / 0 FAIL / 1 BLOCKED**. The BLOCKED entry is `deno` not being
installed locally, correctly reported as BLOCKED rather than PASS. `vitest run`
**1606/1606** (182 files); `tsc -b` 0. Nothing above is merged or deployed.

### What I would tell you to look at first

The three things you named. Concretely:

1. **Production database convergence** ‚Äî not fixed and not claimable. Live is
   **6 objects absent + 1 signature mismatch (`demand_funnel`) + 16 drifted
   columns**; the apply is blocked on `SUPABASE_DB_URL`. CL-44 corrected the
   count, which had been read as "6 absent objects".
2. **The real customer experience** ‚Äî I did not verify the deployed homepage,
   onboarding or personalised homepages in this pass. The evidence available
   read-only is the served bundle and the public routes; the authenticated
   journeys cannot be exercised without a real member session. Treat as
   unverified rather than done.
3. **Payment and authentication proof** ‚Äî unchanged. A successful test build is
   still not proof a customer can sign in, pay, receive the entitlement and
   return to the right place. CL-37/38 cover parts of the settlement path
   locally; the end-to-end round trip remains unproven against production.


## Update 2026-10-22 — CL-47: the reviewed set ABORTS on production (unqualified grants)

**Severity: P1 — launch blocker. Found by rehearsal, not by reading code.**

### What was wrong

`zzzaaa_demand_capture.sql` ends with grants written as bare function names:

```sql
REVOKE ALL ON FUNCTION demand_funnel FROM PUBLIC;
```

That is **not** a shorthand for "the one overload". PostgreSQL resolves the name
to a single candidate and raises `ERROR: function name "demand_funnel" is not
unique` the moment a second overload exists. Live carries an older zero-arg
`demand_funnel` (recorded in the CL-44 evidence). The file's own
`CREATE OR REPLACE FUNCTION demand_funnel(p_business, ...)` at line 471 makes a
SECOND overload, and the bare `REVOKE` at line 549 then has two candidates — so
the statement raises, `ON_ERROR_STOP` aborts the file, and the file dies after
creating the canonical functions but before granting any of them.

This is the **first file in the reviewed apply set**, so the whole convergence
apply aborts at migration 11 of 23. Applying the reviewed set to production
today would not converge anything.

### Why nothing caught it

* **A fresh database passes.** Only the overload the file itself creates exists,
  so the name is unambiguous. The chain is 486/486 clean on `postgres:15`. The
  defect needs the *upgrade* shape.
* **The contract verifier cannot see it.** It probes from the client role; a file
  that aborts mid-way leaves the same client-visible symptom the report already
  records (`demand_funnel` missing). The abort is an apply-time event.
* **A pipeline hid it once.** An earlier direct-apply check in this session read
  `exit=0` because it piped psql into `head`, and `$?` was `head`'s status. The
  rehearsal uses a real exit code, which is why it found this.

### Measured

* **33 unqualified `REVOKE`/`GRANT ... ON FUNCTION <name>` statements across the
  chain name a function that is created more than once** — the same latent class
  (`zz_rpc_tenant_guards_closure.sql`, `077_atomic_xp_award.sql`,
  `111_analytics_events_reconciliation.sql`, ...). Most are revoke-only and
  tolerant of failure; `zzzaaa` is the one that both creates and grants, so it is
  the one that aborts.
* Fixed here: the 14 grant statements in `zzzaaa_demand_capture.sql` are now
  signature-qualified. Verified against the exact failure state (stale zero-arg
  overload present): **exit 0**, previously aborting, and all six functions
  resolve `authenticated=t`.

### Correction: the earlier CL-44 conclusion was wrong (important)

The prior entry concluded live's `demand_funnel` was "exists under a different
signature" and that the CL-44 reconciliation file made the apply safe. **That
conclusion was wrong in the way that matters:** `zzzaaa_demand_capture.sql` sorts
*before* the CL-44 file, so the CL-44 file never ran — the apply had already
aborted. CL-44 remains correct as overload *cleanup* and is harmless, but it is
**not** what makes the apply safe, and it must not be counted as the fix. The fix
is the qualified grants above.

### Rehearsal — now derived from the live reports

`scripts/rehearse_convergence_from_live.sh` replaces the hand-maintained
rehearsal. It reads `verification_report.json`, `column_drift_report.json` and
`convergence_plan.json` and:

1. recreates the CURRENT recorded drift, including the live **stale overloads**
   and the renamed `record_financial_audit(p_action)` parameter — the two hazards
   that only an upgrade exhibits;
2. asserts the drift exists, and **refuses to continue if it does not** (a
   rehearsal that cannot fail proves nothing);
3. applies only the approved set, checking each file's **real exit code**;
4. asserts every recorded object and column is recovered, matching the
   **canonical signature** from `production_contract.json` rather than a bare
   name — so a stale overload cannot be mistaken for a recovery;
5. asserts the upgrade hazards are *resolved*, not merely survived.

**Negative control (three-way, on a live postgres:15, not inferred):**

| State of the database | bare grant (the old file) | qualified grant (the fix) |
| --- | --- | --- |
| fresh — only the overload the file itself creates | **passes** | passes |
| live shape — the stale zero-arg overload recreated | **fails, exit 3**: `function name "demand_funnel" is not unique` | **passes, exit 0** |

The first row is the whole reason this survived 486/486 clean local applies and
a merged PR: on a fresh database the bare form is unambiguous, so nothing is
wrong until an upgrade. The second row is production. The same file, the same
database, opposite results — driven only by whether the stale overload exists.

### The plan changed and was re-reviewed

Regenerating from the fresh live reports added **6 files** that had not been in
the approved snapshot — including the two payment-settlement migrations. The
approval gate correctly refused them (`reviewed set differs from the approved
snapshot`). Each was reviewed for destructive DDL: the only `DELETE`s are inside
a function body and inside a self-test's own fixtures. The snapshot is now
re-approved at **23 migrations**.

`plan_migration_convergence.py` gained an explicit `UPGRADE_HAZARD_MIGRATIONS`
set for migrations the client-role verifier *cannot* observe. It contains one
entry — the `record_financial_audit` rename — with the hazard documented in
place. This is hand-maintained by necessity: anon gets `42501` whether that
function is absent, correct, or wrongly-parameterised, so no client probe can see
the class.

### Also measured this pass: the live gap is larger than the last entry recorded

Live contract verification now reads **15 missing objects + 1 signature drift +
16 drifted columns** (was recorded as 6). The extra nine include
`settle_verified_paystack_payment`, `settle_verified_paddle_subscription` and
`apply_verified_paddle_lifecycle`, which **three deployed edge functions call**
(`paystack-webhook`, `paystack-verify`, `paystack-reconcile`, `paddle-webhook`).

Payment impact is **fail-closed, not silent-success**: the webhook calls the RPC,
gets `PGRST202`, marks the event `failed` and returns `503`, so no entitlement is
granted on an unsettled payment. A real customer would be **charged and granted
nothing** until the RPC exists. That is a launch blocker and confirms the
advertising NO-GO independently of the apply mechanics.

### Caveat on the rehearsal's drift set (state it, do not paper over it)

The rehearsal's drift set comes from `convergence_plan.json`'s recorded items
(rebuilt into the reports by `reconstruct_convergence_reports.py`), which encode
the **live probe that was taken when the plan was reviewed** — not a probe taken
today. So the PASS proves the reviewed set is correct **for the drift as
recorded**, including the two upgrade hazards. It does not prove the live schema
has not moved since.

`scripts/probe_convergence_state.py` must be re-run against live **before** the
set is applied, and the plan regenerated if anything moved. The reconstruction
script says this itself, and it is the reason `plan_migration_convergence.py`
refuses to plan from the placeholder reports. Treat the PASS as
"correctness rehearsed", not "production converged".

### Still BLOCKED (unchanged)

1. **`SUPABASE_DB_URL`** — to apply the 23-migration reviewed set. Now *known safe
   to apply*: rehearsed end to end against production-equivalent drift, including
   the two hazards that only an upgrade exposes.
2. **A valid `GITHUB_TOKEN`** — still `401`; nothing in this pass is merged.
3. **CL-45** — `copilot_messages` confidentiality still has no discriminating
   live evidence; needs a real member JWT or a service-role posture read.


## Addendum 2026-10-22 - read-only production probe: two corrections

A fresh read-only production probe (self-calibrated publishable key, no
credentials, no writes) was run to test the assumption that the recorded
convergence plan had gone stale. It had **not**, and it corrected two things.

### 1. The plan is current, not stale (strengthens CL-12)

Measured against live, the drift is an **exact match** to the recorded plan:

| Set | Recorded | Live | Match |
| --- | --- | --- | --- |
| Missing objects | 15 | 15 | identical by name, empty symmetric difference |
| Column-drift tables | 6 | 6 | identical by name |
| Signature drift | 1 | 1 (`save_meeting_decision`) | match |

Live object tally: **530 OK / 15 missing / 1 drift / 10 unknown** of 556.
Column drift: 16 columns / 6 tables, **all `DEPLOYMENT_DRIFT`, zero
`SCHEMA_DEFECT`**. So the 23-migration set still addresses exactly what is live;
the apply is rehearsed and locally proven (23/23 clean, 23/23 idempotent).
CL-12 remains **BLOCKED on credentials + approval**, not on any unknown.

Also: **35 of 36 edge functions are now DEPLOYED** (only `maxkb-knowledge`, the
deliberately deferred optional integration, is absent). Payments and Email
sections both PASS.

### 2. CL-48 (a NEW finding) - CL-19 is merged but NOT deployed, and still live-broken

The ledger records CL-19 as `IMPLEMENTED, TESTS PASS, MERGED (#522)`. Merged is
not deployed. Direct HTTP evidence, today:

```
OPTIONS /functions/v1/export-business-data  -> HTTP/2 405   (no Access-Control-Allow-Origin)
OPTIONS /functions/v1/email-service         -> HTTP/2 200   access-control-allow-origin: *
```

The source is correct (`index.ts:68` returns 204 on OPTIONS; `getCorsHeaders`
sets ACAO on every response) and the fix is an ancestor of `origin/main`
(`5eb2bd50`, `git merge-base --is-ancestor` = yes). The live artifact simply
predates it. The browser export journey is therefore **unreachable in
production**: a user clicking Export gets an opaque network error because the
preflight never succeeds.

| ID | Sev | Statement | State |
|----|-----|-----------|-------|
| CL-48 | P2 | `export-business-data` CORS preflight still absent in the **deployed** artifact, though fixed and merged in `origin/main` | **MERGED, NOT DEPLOYED** |

Cleared only by redeploying the function, not by any migration:

```
supabase functions deploy export-business-data --project-ref kgsgqvatyleetyquffya
```

CL-20 (the verifier blind spot) is genuinely closed: the verifier now detects
this, which is how it was found (`edge_functions_preflight_failed:
["export-business-data"]`).

### Standing blockers after this probe (unchanged in kind, now precisely bounded)

1. **CL-12** - authorised apply of the 23-migration set. Needs `SUPABASE_DB_URL`
   + owner approval. Clears Database/RPC (15 objects) **and** Database columns
   (16 columns). No unknown remains; the set is rehearsed.
2. **CL-19** - redeploy `export-business-data`. Needs `SUPABASE_ACCESS_TOKEN`.
3. **CL-33** - Actions runner allocation (account-level).

Full detail: `docs/operations/PRODUCTION_RECONCILIATION_PROBE_2026-10-22.md`.

## Update 2026-10-24 (later) - CL-53: the repair was in the chain but NOT in the apply set

The CL-53 fix (`zzz..._internal_caller_guard_restoration.sql`) sorts **last** in
the migration chain, so a fresh replay converges. That is necessary but **not
sufficient**: production is not a fresh replay, it is a **reviewed apply set**,
and the repair was absent from it.

**Measured.** `supabase/contract/convergence_plan.approved.json`
`reviewed_apply_set` held **31** migrations. The file that **creates** the defect
- `zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` - is at index
**19** of that set. The repair was in **no** plan set (`reviewed`, `derived`,
`repair`, `forward_repair`, `closure`, `bounded_replay`, `boundary_closure`).
Consequence: applying the approved set **installs the defect the set is meant to
close** - the graph is left unreachable from the event bus and the Paddle
webhook cannot settle, on the very database the set is converging.

**Root cause (the same class the file already documents).** The plan generator
derives `reviewed_apply_set` purely from **drift reports**. This defect is
invisible to every drift report: each function exists and is healthy; the defect
is only observable by **calling** the function from a JWT-less session. The
repository already has the mechanism for exactly this class -
`SECURITY_REPAIR_MIGRATIONS` in `scripts/validate_convergence_plan.py`, whose own
comment states the generator "will happily return a set that is internally
consistent, hash-verified, and missing the security work". The repair had simply
never been registered there.

**Fix.** Registered the repair in `SECURITY_REPAIR_MIGRATIONS` (+ the mirrored
fallback tuple in `plan_migration_convergence.py`), regenerated the plan from a
**live read-only probe**, reviewed the diff, re-approved the snapshot, and
regenerated the apply-set runbook. `reviewed_apply_set`: **31 -> 32**; the repair
is now index **31**, i.e. **after** the injector at index **19**.

**Verified.**
- `validate_convergence_plan.py` **rc=0** (it correctly refused at rc=12 while
  the approval snapshot said 31 and the set held 32 - the fail-closed guard
  working, not an obstacle).
- `check_convergence_order_dependencies.py` **rc=0**.
- Live read-only probe: **529 ok / 18 missing / 1 drift** (target
  `kgsgqvatyleetyquffya`); regenerated plan reports `missing_objects: 18`.
- Fresh 495-migration chain: exactly **2** unconditional guards survive, both
  the documented load-bearing ones (`diagnose_business`, `is_approval_required`)
  - both `anon`-callable with no authorization signal of their own, which is the
  safety rule's "keep" branch. The other 109 convertible functions were rewritten.
- **Negative control re-run at the pushed SHA `48edfbf0`**: pre-fix guard
  reinstalled -> `db:16` fails `ERROR: Authentication required` (exit 3); repair
  -> PASS. Discriminating, not coincidental.
- Full local CI at the pushed SHA: **30 PASS / 0 FAIL**; DB suites **62 passed /
  0 failed / 4 skipped** (`16_cross_module_journeys` ok, `42_paddle_atomic_settlement` ok).

**Status: IMPLEMENTED + TESTED (local), pushed to `release/pre-ads-combined`,
NOT DEPLOYED** - production writes prohibited under the active freeze. The 42
CL-53 objects remain `owner_decision: PENDING`; advertising **NO-GO**.


## CL-61 — Convergence plan provenance was circular (issue #614) — CLOSED (code+test), NOT DEPLOYED

**Severity: P1** (verification-integrity). **Branch** `fix/issue-614-convergence-provenance`
→ **PR #617**.

### The defect

The plan's primary input, `supabase/contract/verification_report.json`, is
**gitignored**. The approved apply set — the exact migrations to run against
production — therefore could not be re-derived from the committed tree. The only
fallback, `reconstruct_convergence_reports.py`, rebuilt the report **from the
plan**:

```
plan  ──►  report  ──►  plan
```

Evidence derived from its own output proves nothing. A green check on a
hand-carried artifact does not show the approved scope came from trustworthy
evidence, and nothing failed if the report was stale, hand-edited, or captured
against a different project. This is the class the mandate names: a gate that
reports green while the property it claims to check is unverifiable.

The issue also reported "20 missing objects" against the plan's 18. **The "20"
was stale** — both `convergence_plan.json` and `convergence_plan.approved.json`
say `missing_objects=18, items=25, reviewed=32`. No code change was needed for
the count.

### The fix

One direction only, artifact committed:

```
live probe ──► probe_artifact.json (committed) ──► plan ──► approval ──► validation
```

Bound to the candidate commit's **presence in history**, not tree equality —
committing the artifact changes the tree, so tree equality could never hold.

### Three real defects found while verifying

1. **Capture ran at the wrong scope.** Probing the full 1217-object manifest
   reported **100 missing** vs the committed 18. The difference was scope, not
   drift: the contract is defined at frontend **OR** edge-function-referenced
   objects (**558**), which `--include-backend` selects. Unfixed, capture would
   have written evidence inflating the plan ~5×.
2. **The planner crashed instead of refusing** on an artifact path outside the
   repo (`relative_to(ROOT)` → `ValueError`). Tests and operators legitimately
   use a scratch directory. An unhandled `ValueError` and a deliberate refusal
   are indistinguishable by exit code — exactly the ambiguity `expect_refusal`
   exists to prevent. Fixed with `artifact_label()`.
3. **`--allow-inconclusive` needed a justification, not a bypass.** With only
   the publishable key most columns answer `42501`, so `ok=0`. The refusal is
   correct and left intact; it is safe here because PostgREST validates the
   select list against the schema **before** RLS, so a missing column is `42703`
   regardless of read permission. The read-only probe reproduces all 16
   committed drifts exactly. Credential mode is recorded in the artifact.

### Verification (executed)

Captured live, read-only, publishable key self-calibrated from the deployed
bundle (no secret, no writes):

```
missing=18  signature_drift=1  unknown=10  column_drift_tables=16  edge_missing=1
```

Identical to the evidence the current plan was built from — now independently
reproducible from the committed tree.

| Check | Result |
|---|---|
| planner from artifact alone | reviewed set **identical** (32) |
| `validate_convergence_plan.py` | rc=0 |
| `verify_convergence_reproducible.py` | REPRODUCIBLE |
| `test_convergence_provenance_controls.py` | **8/8** (positive + 7 mutations) |
| `test_convergence_guards.sh` | **46 passed, 0 failed** (was 38/4) |
| 4 unittest suites | **34 tests OK** |
| plan determinism (regen → diff) | empty |

**Adversarial controls** — one per closure criterion, each asserted *refused*,
plus a positive control so a guard that refuses everything cannot pass:

| # | Mutation | Expected |
|---|---|---|
| 1 | tampered finding | self-hash mismatch |
| 2 | absent artifact | exit 11, no circular fallback |
| 3 | swapped project | placeholder rejected |
| 4 | stale candidate | not in history |
| 5 | dropped security repair | refused by name |
| 6 | changed migration | hash binding refuses |
| 7 | changed manifest | manifest binding refuses |

The 4 previously-failing shell guards fed raw drift reports the planner no
longer reads; rewritten for the artifact contract (15/15b/15c/16/17), each
preserving its original intent.

### Evidence discipline

- **Implemented:** 7 scripts + committed artifact + tests (in tree, PR #617).
- **Passed:** the table above (each named check observed locally).
- **Deployed:** **not claimed** — verification-tooling change, no runtime surface.
- **CI:** all checks red, but **failure occurs before runner allocation**
  (24/24 jobs `runner=''`, `steps=0`; 0/30 runs succeeded repo-wide). This is the
  documented account-level runner outage (CL-13), **not a code signal**. Local
  evidence is the only available proof until the quota resets.

### Status

**IMPLEMENTED + TESTED, NOT DEPLOYED.** Production writes prohibited under the
active freeze. This closes the **provenance** blocker only; the **live
convergence** blocker (CL-12, needs `SUPABASE_DB_URL`) is unchanged and still
gates the advertising decision. **Advertising: NO-GO.**

## CL-62 — the coverage check read planner output, not the applied set — CLOSED (code+test), NOT DEPLOYED

**Severity: P1** (verification-integrity). Raised in review as item 3.

### The defect

`check_reviewed_set_table_coverage.py` defaulted to
`supabase/contract/convergence_plan.json` — **planner output**. The set that is
actually applied comes from `convergence_plan.approved.json`
(`apply_convergence_plan.sh` -> `validate_convergence_plan.py`). Planner output
is inert until a separate approval pins it, and a migration can be **approved
without appearing in the plan**.

That divergence is not hypothetical: the review process itself widens the
approved set — `reviewed_apply_set` went **31 -> 32** when the CL-53 repair was
registered. A migration added to the approval but not to the planner would be
applied to production while never being coverage-checked. That is precisely the
`security_audit_log` failure this check exists to catch.

Worse, the apply path calls the checker with **no `--plan`**, so production was
validating the plan while applying the approval.

### Why nothing caught it

`CoverageCheckIsWired` asserts exit 0 on the real repo. The committed plan and
approval hold **identical** sets today, so both inputs produce the same verdict
and a wrong-input bug is invisible. The test proved the script runs, not that it
reads the right file. This is the same class as a guard that feeds a retired
input: it passes without exercising the property it claims.

### The fix

Default is now the approved snapshot, with `APPROVED_FILE` honoured so the
checker reads the same document as the apply path. An **absent or malformed**
approval is **INCONCLUSIVE (exit 2)** rather than a silent fallback to planner
output — a fallback would reintroduce the blind spot quietly. `apply_convergence_plan.sh`
distinguishes the two failure modes so a production apply reports the real cause.

### Regression test (`tests/test_coverage_check_reads_approved.py`, 9 tests)

Covers the **discriminating** case rather than the agreeing one:
- positive control — the fixture migration really is unsafe alone (exit 1);
- **approved wider than the plan** — plan 0, approval 1, asserted to differ;
- **approved narrower than the plan** — the mirror case;
- default input names the approved document and not planner output;
- absent approval -> 2; malformed approval -> 2; `APPROVED_FILE` honoured.

**Non-vacuity proven:** against the pre-fix checker **5 of 9 fail**
(`absent_approved_snapshot_refuses`, `env_override_is_honoured`,
`malformed_approved_snapshot_refuses`, `default_reads_the_approved_snapshot`,
`source_names_the_approved_document`); against the fix, **9/9 pass**.

### Wired into CI

Added `tests.test_convergence_set_table_self_sufficiency` (6 tests, previously
written but **never run in CI**) and `tests.test_coverage_check_reads_approved`
to the `convergence-plan-guards` job. Exact CI command runs locally: **49 tests OK**.

### Verified (executed)

| Check | Result |
|---|---|
| `test_convergence_guards.sh` | **46 passed, 0 failed** |
| `test_convergence_provenance_controls.py` | **8/8** |
| `verify_convergence_reproducible.py` | REPRODUCIBLE |
| `validate_convergence_plan.py` | rc=0 |
| Python suites (8 modules) | **64 tests OK** |
| Exact CI unittest command | **49 tests OK** |
| pre-fix negative control | **5/9 fail** |
| `apply_convergence_plan.sh` syntax | `bash -n` OK; both branches exercised |

Today the verdict is unchanged (32 migrations, 12 SQL-language reads, exit 0) —
the plan and approval agree. The fix removes a latent divergence, it does not
change a current result. That is stated plainly rather than presented as a
rescue.

### Status

**IMPLEMENTED + TESTED, NOT DEPLOYED.** Verification tooling; no runtime surface.
CL-12 (live convergence, needs `SUPABASE_DB_URL`) is unchanged. **Advertising: NO-GO.**

## CL-62 review — independent verification at the true PR head — REVIEWED, findings recorded

**Reviewed SHA: `c5c48206`**, not `5c0f2f8b`. The branch moved after my last push:
a parallel session added one commit on top of mine. Reviewing `5c0f2f8b` would
have reviewed a superseded revision, so the review targets the actual head.

### Finding 1 (P1, FIXED by the parallel commit) — my CI wiring was broken

`verify_convergence_reproducible.py` binds the approved plan to the commit the
probe ran against and **exits 13** when that commit is not in history
(`provenance_artifacts.assert_candidate_in_history` ->
`git merge-base --is-ancestor`). The artifact is committed *after* the probe, so
its candidate is always behind HEAD. The `convergence-plan-guards` job I wired
left its checkout at the default `fetch-depth: 1`, so a depth-1 checkout cannot
resolve the candidate and the gate fails **for a wiring reason while reporting a
provenance reason**.

**Reproduced independently, not accepted on assertion:**

| Environment | `git cat-file -t <candidate>` | repro gate |
|---|---|---|
| `--depth 1` clone | `fatal: could not get object info` | **exit 13** |
| full clone | resolves | **exit 0** |

The fix (`fetch-depth: 0` on that job's checkout) is correct and complete — one
checkout covers all three steps. Verified the other two steps pass even when
shallow, so no step is left stranded, and the `unittest` list needs no history
(51 tests pass in a shallow clone).

**Why I missed it:** my worktree is a full clone, so the gate passed locally.
The environment differed from CI in exactly the one dimension that mattered. A
local green on a full-history checkout is not evidence about a shallow CI
checkout.

### Finding 2 (verified, no defect) — the apply set is unchanged

The PR edits `convergence_plan.approved.json` and `convergence_plan.json`, which
determine what reaches production. The edits are **metadata only** (provenance
binding, `generated_from`, and additional `defined_in` sources). Checked
programmatically against the base:

    reviewed_apply_set: base=32 head=32 IDENTICAL

No migration scope change. The approval now pins the probe artifact
(`probe_artifact_sha256`, `candidate_sha`, `candidate_tree_sha`).

### Finding 3 (adversarial, no hole) — CL-61's tamper resistance holds

Attacked the committed artifact directly rather than trusting the design:

| Attack | Result |
|---|---|
| Forge `summary.missing` → 0 | **exit 12** — self-hash mismatch, "evidence was modified after capture" |
| Forge `candidate_sha` to an invented commit **and recompute the self-hash** | **exit 13** — not in history |

The second matters most: recomputing the hash defeats a self-hash-only scheme,
and the history binding is what catches it. A fabricated candidate cannot be
made to pass.

### Finding 4 (adversarial, no hole) — empty-set fail-open is guarded upstream

`check_reviewed_set_table_coverage.py` returns 0 on an empty set. Traced the
apply path: `SET` comes from `validate_convergence_plan.py --verify-live`
stdout, **not** the file directly, and that validator permits an empty set only
with independent live proof. Confirmed the validator emits exactly the approved
set (32 == 32, IDENTICAL), so the checker's input matches what is applied.

### Finding 5 (verified, not weakened) — the fixture change preserves refusals

`test_auth_audit_convergence_guard.py` now builds a genuinely bound approval via
`tests/_provenance_fixture.py`. The refusal test still asserts
`returncode == 11`; the fixture only supplies binding for the *passing* case.
The guard was not softened to accommodate the new validator.

### Verification at `c5c48206` (full clone, CI-equivalent)

| Check | Result |
|---|---|
| `test_convergence_guards.sh` | 46 passed, 0 failed |
| `test_convergence_provenance_controls.py` | 8/8 |
| `verify_convergence_reproducible.py` | **exit 0**, REPRODUCIBLE |
| `validate_convergence_plan.py` | rc=0 |
| CI unittest (7 suites) | **51 tests OK** |
| apply set vs base | **IDENTICAL** |
| negative control (remove `fetch-depth: 0`) | test **FAILS** — non-vacuous |
| tree | CLEAN |

### Lesson recorded

**A gate that passes locally on a full-history checkout says nothing about the
same gate on a shallow CI checkout.** When a check walks the commit graph
(`merge-base`, `rev-list`, blame), the checkout depth is part of the check's
contract, not an environment detail. Verify the gate in the environment it runs
in — for CI wiring, that means a `--depth 1` clone, not the dev worktree.

### Status

**Reviewed at `c5c48206`.** Two defects found across the branch: mine (wrong
input document, CL-62) and my wiring (shallow checkout, Finding 1) — both now
fixed. The apply set is unchanged and tamper resistance holds. **NOT MERGED** —
merge is a separate authorization. **Advertising: NO-GO**; live convergence
(CL-12) remains blocked on `SUPABASE_DB_URL`.

## Session (2026-10-16, cont.): #622 — the gate could only fire where it does not exist

Verifying issue #622's trigger-gap claim surfaced a sharper fact than the issue
states, so the reproduction mattered.

### The claim, and what verification actually showed

#622 says the guards job does not run on release-branch PRs because
`branches: [main]`. Verified true, and confirmed by **timeline and job list**
rather than by reading the filter:

- The workflow ran on this branch at **15:41 and 15:48** — both `pull_request`
  events on `head_sha` `6b18b082` / `010bf93e`, and both ran 9 jobs
  **including `convergence-plan-guards`**.
- The last such run is `15:48:16Z`; commit `c69684a8` is `15:51:34Z`. The
  workflow has not run on this branch since. **CORRECTION (see below): the
  governing file is the HEAD branch's, not the base branch's.** The initially
  recorded explanation — "GitHub evaluates the trigger from the base branch's
  workflow file" — was wrong and is disproved by the discriminating case below.
  What is true and measured: the workflow stopped firing after the retarget and
  started again at `4660f7ad`, the first commit whose head file widened the
  branch list.
- `changes` shows the run carried `pull_requests: [(617, 'release/pre-ads-combined')]`
  — the PR the trigger then stopped matching.

**The sharper fact:** `main` does not contain the `convergence-plan-guards` job at
all. `git show origin/main:.github/workflows/schema-drift.yml` lists 8 jobs;
the release branch lists 9. The job was added on the release branch. With
`branches: [main]` the gate could only fire in the one repository state that
does not contain it. A check that cannot run cannot fail.

### A second instance the issue missed

The `paths:` filter did not list the guard scripts themselves —
`verify_convergence_reproducible.py`, `test_convergence_provenance_controls.py`,
`provenance_artifacts.py`, `capture_probe_artifact.py`,
`test_convergence_guards.sh`, `check_reviewed_set_table_coverage.py`. **Editing a
guard did not run the guard.** Same green-by-absence shape as the branch filter,
one level down. Both fixed.

### Scope

Widened `pull_request.branches` to `[main, 'release/pre-ads-*',
'reconcile/pre-ads-*']` and mirrored it on `push`; added 12 paths including
`tests/test_*.py`. Enumerated the jobs first and confirmed every one is
read-only (no deploy, no `psql -f` against a live host, no secrets beyond the
default token) before widening — the mirror of #622's own caution against
silently broadening shared workflow scope.

### Guard + non-vacuity

`tests/test_ci_trigger_coverage.py` (5 tests) parses the trigger as text (the
repo ships no YAML dep and CI runs `python3 -m unittest`). Negative control:
restoring the pre-fix trigger **fails 3 of 5**. Wired into the
`convergence-plan-guards` job; CI list now 8 suites / 56 tests.

One parser bug worth remembering: my first `listed_under()` stopped at the first
`#` inside a list, so it silently verified only entries *above* the comment —
the exact false-pass the test exists to catch. A list parser must skip comments
or it reports a partial list as the whole.

### Verified (full clone)

56 tests OK (was 51) · guards 46/0 · controls 8/8 · reproducible exit 0 ·
validate rc=0 · YAML valid, 9 jobs · approved set **IDENTICAL** to base ·
negative control fails. Not merged; production frozen; **ads NO-GO**.

### Rehearsal executed on PostgreSQL 17.11 (production is 17.x) — REHEARSAL PASS

Ran the credential-free convergence rehearsal end to end. Local evidence only;
production remains frozen and unmodified.

**Why the version matters:** production reports PostgreSQL **17.x**; every
rehearsal in the ledger before now ran on the `postgres:15` image, so the
upgrade path had never actually been exercised on the major version that will
receive it. `postgres:17` pulled `17.11` — same major, so the DDL surface
(improved `CREATE OR REPLACE` handling, stricter function-parameter rules)
matches.

**Chain:** `ci_shim` + all **496 migrations apply cleanly, 0 failures** on a
fresh `17.11` database. That is stronger than the recorded baseline; no
regression.

**Rehearsal (`scripts/rehearse_convergence_from_live.sh pg17 avenize`):**
- Step 1 recreated the CURRENT live drift from committed evidence: **18 missing
  objects**, **1 signature drift** (`save_meeting_decision`, live 3-arg vs
  canonical 4-arg), **16 drifted columns across 6 tables**.
- Step 2 asserted the drift existed (a rehearsal that cannot fail proves
  nothing) — the stale zero-arg `demand_funnel`, the `record_financial_audit
  (p_action)` rename, and the absent 4-arg `save_meeting_decision` all present.
- Step 3 applied **only the 32-migration reviewed set**. No abort.
- Step 4: **all 34 drift assertions recovered** — 18 objects, 16 columns.
- Step 5 resolved both **upgrade hazards**: `record_financial_audit` now has
  `p_event_type` and no `p_action`; `save_meeting_decision` 4-arg present.
- **RESULT: REHEARSAL PASS.**

**Idempotency:** the 32-migration set re-applied a second time — **32/32, 0
failures.**

**Security suites on 17.11 (the specific asks):** security-event isolation
`08` PASS · auth rate-limit RPC lockdown `18` PASS · channel messaging
authorization `28` PASS · money-table write lockdown `17` PASS · RLS attack
suite `04` PASS.

**One instrumentation note, resolved as environmental not a defect.** Running
all 67 SQL suites sequentially in ONE database reported 9 failures. Four of them
(`10`, `11`, `12`, `13`) **pass on the clean full chain and fail only on the
rehearsal database** — their teardown does `DELETE FROM public.businesses`,
which `audit_row_change` blocks while child `audit_logs` rows exist. That is a
property of the rehearsal database's mutated shape, not of the migrations. The
runner already documents this exact class ("10-13 pass alone and fail after a
long sequential run") and gives each suite its own clone; my first pass ran them
in one session and reproduced the artifact the comment describes. `01/02/03` are
RETIRED by the runner with equivalent coverage named.

**What this does and does not establish.** It establishes the reviewed set is
safe to *attempt*: it applies without abort on the production major version and
recovers every recorded drift item, twice. It does **not** establish that
production has converged — that still requires `SUPABASE_DB_URL` and the apply
itself. **CL-12 remains BLOCKED.** Advertising remains **NO-GO**.

### Correction — the trigger mechanism I first recorded was wrong

I claimed "GitHub evaluates the trigger against **the base branch's** workflow
file." My own evidence disproves it, so I am correcting the record rather than
leaving an unverified mechanism standing.

**The discriminating case.** Same PR (#617), same base branch
(`release/pre-ads-combined`), and the base file stayed at `branches: [main]`
throughout the whole window:

| head | head file `branches` | schema-drift runs |
| --- | --- | --- |
| `c918aab9` | `[main]` | **0** |
| `4660f7ad` | `[main, release/pre-ads-*, reconcile/pre-ads-*]` | **1** |

If the base file governed, `[main]` on the base would not match a PR targeting
`release/pre-ads-combined`, and **neither** commit would fire. `4660f7ad` fired.
The **head** branch's file is what takes effect here. The reason a release-branch
copy runs at all is that the workflow also exists on the default branch; my
"base branch" wording inverted the actual rule.

Confound checked and excluded: `paths:` does not list `docs/**` or `AGENTS.md`,
and the PR's changeset does include `.github/workflows/**`, so the paths filter
was satisfied for the earlier commits too. The only variable that changed between
the silent and firing commits is the head file's branch list.

**What the fix still is.** Verified, not inferred: `convergence-plan-guards` now
appears in the run, and the workflow fires at `4660f7ad` / `67085b1e` after
firing nowhere between the retarget and the fix. Only my *explanation of the
mechanism* was wrong; the branches change itself is still needed and still works.

**Overlap with parallel sessions (the fifth collision pattern).** Two parallel
PRs already fix the branches gap — **#624** (`release/pre-ads-combined`) and
**#625** (`reconcile/pre-ads-final-certification`). I did **not** open a third.
My branches change therefore **duplicates** theirs.

My **unique** contribution is the second gap those do not cover: the `paths:`
filter omitting the guard scripts. Verified against #624's own diff — it adds no
guard script to `paths`, and its test (`test_paths_filter_still_present`) asserts
only that a `paths:` key exists, not that the guards are in it. E.g.
`scripts/verify_convergence_reproducible.py` — the file the branch fix exists to
make reachable — is still not in `paths`, so editing it triggers nothing.

**Disposition:** the branches hunks on this branch conflict with #624/#625. The
integration owner should land the paths coverage alongside the branches fix
(#624 for the release line) or keep both here, but must not merge both as-is.
Not merged by this session.

**Lesson.** I wrote the base-branch explanation into a PR comment and a commit
message *before* testing it, and it read as authoritative because it was specific.
A mechanism claim about CI is cheap to falsify with one table of same-base,
different-head runs; I should have built that table first.

## CL-63 — #622 trigger overlap: integrated into #617 (no duplicate PR) — MERGED to branch, NOT DEPLOYED

The previous entry left the #622 overlap unresolved ("the integration owner
should land the paths coverage alongside the branches fix ... must not merge
both as-is"). That is now done, in the way the overlap allows.

### What was reconciled, and why it was the canonical form

Three PRs fixed the same defect: **#617** (this branch), **#624**, **#625**. I
did not open a fourth. Instead I merged #624's fix into #617 and kept both
tests, so one PR carries the whole fix.

The two forms differed:

| Branch | `pull_request.branches` |
| --- | --- |
| #617 (before) | `main`, `release/pre-ads-*`, `reconcile/pre-ads-*` (globs) |
| #624 / #625 | `main`, `release/pre-ads-combined`, `reconcile/pre-ads-final-certification` (exact) |

**The exact form is the correct one, and my glob form was over-broad.** Four
pre-ads branches exist:

```
release/pre-ads-combined                 3 PRs (all states)
reconcile/pre-ads-final-certification   18 PRs
release/pre-ads-final-certification      0 PRs
reconcile/pre-ads-final-fail-closed      0 PRs
```

The globs would run the entire 9-job workflow on the two branches that carry no
PR — spending Actions minutes to gate nothing. Adopting the exact form also
makes the two hunks identical, so the merge does not pick a winner between two
implementations of one fix.

### The only conflict was a comment — and it carried a false claim

The `branches:` list was already byte-identical on both sides; the conflict was
entirely in the explanatory comment. #624's comment asserted:

> For `pull_request` events GitHub reads the trigger from the BASE branch's copy
> of this file, so widening it only on main would not make it run on a PR
> targeting release/pre-ads-combined.

That is the claim this branch had already **empirically disproved** (same base,
different head: `c918aab9` fired 0 runs, `4660f7ad` fired 1). Merging #624's
text as-is would have reinstated a disproved explanation into the file that
documents why the fix exists. Resolved with the measured statement instead.

### Evidence

| Check | Result |
| --- | --- |
| Merge #624 into #617 | 1 conflict, comment-only; resolved |
| `tests/test_ci_trigger_coverage.py` (6) + `test_schema_drift_trigger_covers_release_branches.py` (6) on merged tree | **12/12 OK** |
| Full `python3 -m unittest discover -s tests` | **78/78 OK** |
| `scripts/test_convergence_guards.sh` | **46 passed / 0 failed** |
| `scripts/verify_convergence_reproducible.py` | REPRODUCIBLE, rc=0 |
| `scripts/test_convergence_provenance_controls.py` | **PASS=8 FAIL=0** |
| Workflow structural check (no markers, 9 jobs, 3 branches, 37 paths) | OK |
| Merge delta vs prior #617 head | 3 files, +226/-21; no #617 content lost |

Negative control: reverting the trigger to `branches: [main]` fails **2** of the
combined tests; restoring passes. The tests are non-vacuous.

**Observable effect of the fix (not inferred):** before the widened trigger,
`convergence-plan-guards` was absent from the PR's run list (`check-runs
total_count = 0`). After, `Schema Drift Check` runs on the PR head and lists
**9 jobs including `convergence-plan-guards`**. That is the defect closed: the
gate now executes where the files it verifies change.

### State

`IMPLEMENTED -> TESTED -> MERGED (to fix/issue-614-convergence-provenance)`.
Pushed `34b57467`. **NOT DEPLOYED** and the checks still report failure — every
job fails with `runner_name: ""`, `steps: 0`, i.e. **before runner allocation**.
That is the account-level Actions condition, not this change. A gate that is
reachable but cannot obtain a runner is still not a gate; it is the next
blocker, recorded separately as CL-64.

## CL-64 — CI checks are reachable but cannot obtain a runner — BLOCKED (account-level)

The #622 trigger fix (CL-63) made the gate *reachable* on the PR. It did not make
it *run*. This is the distinct, next blocker and it is not a code defect.

### The measurement, and the field that proves it

Every job in every workflow fails with:

```
runner_name: ""   steps: 0   conclusion: failure   (~3-6s)
```

`steps: 0` with no `runner_name` means the job failed **before runner
allocation**. GitHub assigns `runner_id`/`runner_name` and begins `steps` only
once a runner picks the job up; neither happened. A run `conclusion: failure`
therefore cannot be read as a test result — it is indistinguishable in the UI
from a real failure, which is why the distinction has to be made on
`runner_name`/`steps`, not on the conclusion.

Evidence of scope: of the most recent 100 workflow runs across all workflows,
**0 succeeded**; all 9 jobs of the `Schema Drift Check` run on head `34b57467`
show `runner=""`, `steps=0`.

### Remedies attempted, and what each showed

| Remedy | Result |
| --- | --- |
| Re-dispatch a normal workflow | Fails identically, `runner=""`, `steps=0` |
| Dispatch the self-hosted lane (`[self-hosted, Windows, X64, avenize-free]`) | Job sat **queued**, never allocated — no runner is registered for that label |
| Read Actions billing/quota (`/users/{u}/settings/billing/actions`) | **403 Resource not accessible by integration** |
| List runners (`/repos/{r}/actions/runners`) | **403 Resource not accessible by integration** |

The self-hosted lane is the one zero-cost route that would bypass the hosted
allowance entirely. It exists in the workflow file but has no runner attached,
so it queues forever. The 403s mean the token is valid but lacks the billing and
administration scopes, so the account state cannot be read from here.

### Why this is not fixable from the repository

Runner allocation is an account-level decision made by GitHub before any
workflow content is read. No edit to a workflow can cause a runner to be
assigned. Two account-level causes fit the evidence and both require the owner:
an exhausted included-minutes allowance on a private repository, or Actions
disabled/restricted at the account or organisation level.

This also means the check state on any PR is not a code signal right now.
Local verification is the only truthful evidence, and it is green (CL-63).

### Exact owner action

1. Settings → Billing and plans → confirm the Actions spending limit is not `$0`
   and the included allowance is not exhausted for this repository.
2. Account Settings → Actions → confirm Actions is enabled at the account level.
3. If a zero-cost path is preferred: register the existing self-hosted runner
   lane (`[self-hosted, Windows, X64, avenize-free]`) so the queued job can run.

Until one of those is done, every check on every PR reports red for a reason
that is not the code. Recorded so it is not mistaken for a test failure.

### State

`BLOCKED` — external, account-level. Not convertible to PASS by any change in
this repository. Advertising remains **NO-GO** on this and on CL-12.

## CL-63/CL-64 local evidence at integrated head (34b57467 → d9fd87f4)

Because GitHub cannot allocate a runner (CL-64), the only truthful evidence for
this commit is the repository's own zero-cost local route, run against the
integrated tree. Every command is the one CI runs; nothing was weakened.

| Gate | Command | Result |
| --- | --- | --- |
| Typecheck | `npx tsc -b --noEmit` | **rc=0**, no output |
| Unit suite | `npx vitest run` | **1668 passed / 1668** (190 files) |
| Build | `npm run build` | **rc=0** (domain normalization, 38/38 social metadata, 36/36 marketing shell) |
| Trigger tests | `unittest tests.test_ci_trigger_coverage tests.test_schema_drift_trigger_covers_release_branches` | **12/12 OK** |
| Repo python suite | `python3 -m unittest discover -s tests` | **78/78 OK** |
| Convergence guards | `bash scripts/test_convergence_guards.sh` | **46 passed / 0 failed** |
| Reproducibility | `python3 scripts/verify_convergence_reproducible.py` | **REPRODUCIBLE**, rc=0 |
| Provenance controls | `python3 scripts/test_convergence_provenance_controls.py` | **PASS=8 FAIL=0** |
| Governance | `npm run avenize:governance` | **RELEASE APPROVED**, COMPLIANCE 100% (26/26), **P0=0 P1=0 P2=0 P3=0 P4=0** |

Note on a log line that looks like a failure: `vitest` output contains
`FAIL: accessible-name debt GREW.` That text is emitted by the **negative-control
test** in `tests/frontend/lib/accessibleButtonNames.test.ts`, which deliberately
introduces an unnamed icon button to prove the detector fires. The suite exit
code is 0 and the standalone gate reports `PASS: no button lacks an accessible
name`. It is expected fixture output, not a result.

Environment note: the worktree had no `node_modules`; rather than a full
`npm ci` (slow, and the directive warns about workstation load), the existing
installed tree was symlinked in. `tsc`/`vitest`/`vite` all resolve through it and
produce the results above. This is a local convenience only and does not affect
what CI would run.

### What this does and does not establish

Establishes: the #622 trigger fix and its integration are correct at this commit,
and no gate in the repository's own governance set regresses.

Does **not** establish: deployment. Nothing here is live, and CL-12 (production
convergence) is still blocked on `SUPABASE_DB_URL`. Advertising remains **NO-GO**.

---

## Update — 2026-10-25: CL-12 rehearsal PASS; deployed commit identified; deploy path corrected

### CL-12 (production convergence) — remediation REHEARSED, apply still BLOCKED

Ran the directive's Priority 1/2 rehearsal on an isolated postgres:15 container
(port 55433, **0 production writes**). Unlike a plan check, this rehearsal can
fail: it recreates today's live drift, asserts the drift exists, applies the
reviewed set, then asserts recovery.

- **496/496** migrations apply cleanly; drift sourced from my own live probe
  (`ok 529 / missing 18 / drift 1`), so it cannot certify a stale shape.
- **REHEARSAL PASS** — 32/32 reviewed migrations applied without abort;
  **19/19 objects + 11/11 columns** recovered.
- Upgrade hazards are **resolved, not survived**: `record_financial_audit`
  `p_action` → `p_event_type`, and `save_meeting_decision` 4-arg restored via the
  overload-ambiguity closure (which raises if ambiguity remains).
- Full DB suite on the converged database: **62 passed / 0 failed / 4 skipped**.
  The 4 are honest: 3 retired legacy suites plus `44_ads_payment_reference_proof`,
  instrumented as "needs production evidence — not a pass".
- Priority 3 controls individually confirmed: Paystack atomic settlement
  (incl. failure rollback + conflicting-accounting replay), Paddle settlement,
  export authorization (8 groups incl. cross-business owner isolation and
  inactive-owner fail-closed), tenant RPC authorization, entitlement activation,
  verified payment→entitlement journey, copilot + notification confidentiality,
  public booking tenant isolation, cron authorization, function privilege closure.

Evidence: `docs/operations/CL12_REHEARSAL_EVIDENCE_2026-10-25.md`.
**CL-12 stays BLOCKED on `SUPABASE_DB_URL` + a verified restorable backup.**
The remaining work is an authorized apply, not an investigation.

### Deployed commit — IDENTIFIED

The live bundle is **content-identical to a build of `main`** after normalizing
the only two things that legitimately differ between builds of the same source
(chunk hashes; build-time env injection). Verified byte-for-byte at equal length.

Honest caveat: this is content equality, not a signed provenance record. It
proves the deployed *source* is `main`; it does not prove a branch ref, and it
cannot separate two commits with identical frontend source.

### Deploy path — CORRECTED (was wrong in the docs)

`cloudflare-production.yml` has **never succeeded: 38 failures / 0 successes**,
every failure pre-allocation (`runner=""`, `steps=0`). `cloudflare-preview.yml`:
40 failures, 0 successes. Zero successes across the last 200 runs of any workflow.

Production is nonetheless live and current with `main`, so it is **not** deployed
by that workflow. The consistent explanation is a dashboard-configured Cloudflare
Workers **git integration** (`wrangler.jsonc` declares no build/deploy command,
which is where a repo-driven command would live). Prior docs describing promotion
as a manual `workflow_dispatch` "PROMOTE" run were misleading and are corrected;
the operator must confirm the dashboard configuration, since the integration is
not declared in the repository.

Evidence: `docs/operations/DEPLOYED_COMMIT_AND_CI_PATH_2026-10-25.md`.

### CL-64 (CI runner) — still BLOCKED

Re-measured: runs now queue before failing, but still `runner=""`, `steps=0` —
no runner is ever allocated, so no check is a test result. The token cannot read
the account state (billing/permissions/runners all 403).

### Environment trap worth recording

The `/tmp/integ` worktree had **no `node_modules`**, so governance reported
`RELEASE BLOCKED (P1=3)` on `types.clean` + `units.pass` and `npx tsc` printed
"This is not the tsc command you are looking for". Both were **environmental,
not code**. After confirming the dependency sets were identical and symlinking
the installed tree: `tsc` rc=0 and governance returned **100% (26/26), RELEASE
APPROVED, P0–P4=0**. A red governance run in a worktree without dependencies is
not a code signal.

---

## Update 2 — 2026-10-25: preflight revalidation against TODAY's live state

Step 2.1-2.2 of the mandate requires revalidating the reviewed set against the
*current* production report, not the snapshot it was built from. Done, read-only.

### The drift set is unchanged since approval
Fresh probe vs the committed probe artifact the approval binds to:
**identical enumerated `(kind, name)` sets** — same 18 missing, same single
signature drift (`save_meeting_decision`), same project ref
`kgsgqvatyleetyquffya`, live at 529 ok. `approve_convergence_plan.py --check`
confirms "approval matches the current plan and its bound inputs". So the existing
approval is *current*, not stale — no re-approval needed before the apply.

### The reviewed 32-file set covers 18/18 live drift items
Checked by regex over the approved set's own SQL. `settle_verified_paystack_payment`
and `can_export_business_data`/`can_export_scoped_data` — the two launch-critical
groups — are both in the set. The signature drift is covered twice over: the
canonical definition AND the stale-overload drop are both present.

### Gap closed: the apply path had no TARGET guard
It pinned the set, the order, the coverage and the backup acknowledgement — but
nothing bound the database being written to. A correct, approved set pointed at
the wrong project would have applied without objection.

`scripts/check_convergence_target_identity.py` closes it, wired in before any
connection: resolves the project ref from the URL host (direct or pooler) without
connecting, and FAILS CLOSED on an unknown shape rather than assuming it is fine.
Exit 2 no URL / 4 mismatch / 5 undeterminable; URL and password never printed.

Guard suite **52/52** (was 47); provenance controls **8/8**.

Evidence: `docs/operations/CL12_PREFLIGHT_REVALIDATION_2026-10-25.md`.

### Status unchanged
No production writes. Live database remains **529 ok / 18 missing / 1 drift**.
CL-12 still BLOCKED on `SUPABASE_DB_URL` + a verified restorable backup. The
apply itself is now as safe as the repository can make it without the credential:
set pinned, order checked, coverage enforced, target bound, backup acknowledged,
each file atomic, ledger append-only.
