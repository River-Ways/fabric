# AI Developer 2 — Database & Security Closure Handoff

**Date:** 2026-10-26
**Owner:** AI Developer 2 (database-convergence + authorization workstream)
**Handoff to:** AI Developer 1 (integration lead) for the combined candidate
**Branch:** `fix/db-authz-closure-and-planner-columndrift`
**Commit SHA:** `d022ab9` (parent `19ab766` = `origin/main`)
**Authority:** read-only against production; no apply, write, deploy, merge,
billing change, or freeze lift. Production freeze unchanged.

## 1. Recommended canonical migration candidate

**`integrate/pre-ads-authz-closeout` @ `f91e0bccdd8d7fbe377651937d698b2b74be3005`
(507 migrations).**

Reasons, all measured:

| Candidate | SHA | Migrations | Rehearsal |
|---|---|---|---|
| `integrate/pre-ads-authz-closeout` | `f91e0bc` | 507 | **507/507 applied clean** |
| `integrate/pre-ads-certification-20261023` | `9c6bea0` | 504 | not rehearsed |
| `release/pre-ads-combined` | `84c6783` | 496 | not rehearsed |
| `reconcile/pre-ads-final-certification` | `a363287` | 494 | not rehearsed |
| `origin/main` | `19ab766` | 466 | 467/467 (with this branch) |

`integrate/pre-ads-authz-closeout` is the only candidate that (a) carries the
largest chain, (b) already fixes the authorization regression (Defect B), and
(c) applies 507/507 on a fresh `postgres:15`. **It is not sufficient on its
own** — see Defect C.

Do not treat the 33/34-migration framing as settled: I could not identify any
33- or 34-entry migration plan on any branch. The reviewed convergence plan is
**13 migrations** (`convergence_plan.approved.json`), and the candidates differ
by whole-chain size (466→507), not by a 33-vs-34 step. **This discrepancy is
unresolved and needs the integration lead's source** before any apply.

## 2. Reconciled migration list

Not a hand-maintained list — it is generated and hash-pinned:

- `scripts/plan_migration_convergence.py` derives the plan from the live reports.
- `supabase/contract/convergence_plan.approved.json` pins the reviewed set and a
  SHA-256 per migration.
- `scripts/validate_convergence_plan.py` → **exit 0**; proposed set and approved
  snapshot are both 13 entries, same order, same hashes; independent
  `sha256sum` recomputation matches.
- Approval agrees with the plan: `approve_convergence_plan.py --check` →
  "approval matches the current plan".
- The approved set covers the production drift: **16/16 drifted columns** and
  **`comment_attachments`** are created by the approved migrations.

## 3. Confirmed defects — status through the complete sequence

### Defect B — authorization regression (FIXED on the candidate already)

`zz_rpc_role_authorization_closure.sql` revoked browser access to
`run_business_health_audit`, `run_system_health_audit` and `enforce_approval`;
all three are called from the browser (`SelfAudit.tsx`, `ControlAuditHub.tsx`,
`Approvals.tsx`). `integrate/pre-ads-authz-closeout` adds
`zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql`, which restores
`authenticated` and keeps `anon` out. **Measured on the candidate chain:**

```
enforce_approval            anon=f authenticated=t service_role=t
run_business_health_audit   anon=f authenticated=t service_role=t
run_system_health_audit     anon=f authenticated=t service_role=t
```

It also closes a wider leak than the brief described — the `REVOKE ... FROM
anon, authenticated` idiom never removed the default `PUBLIC` grant, so
`apply_goods_receipt`, `broadcast_notification` and `calculate_level` were
anon-reachable. The candidate's closure revokes `FROM PUBLIC, anon` and they now
measure `anon=f`.

**Production confirms the defect is real and latent:** on live,
`enforce_approval` and `run_business_health_audit` are `f|f|t` and
`run_system_health_audit` is `f|t|t`. The live database was hand-extended, so the
grant half is masked there; it is fatal on any chain-built database.

### Defect C — both audit bodies reference columns that do not exist (OPEN on the candidate)

This is the finding the candidate's grant fix exposes. **Measured on the
candidate's own 507-migration chain**, called at runtime as an authorized
business member:

```
run_business_health_audit: ERR -> column i.contact_id does not exist
run_system_health_audit:   ERR -> column "freshness_tier" does not exist
```

The candidate's file `zz_rpc_tenant_guards_closure.sql` writes
`FROM invoices i WHERE i.business_id = ... AND i.contact_id IS NULL` (line 17)
and `FROM entity_freshness WHERE ... freshness_tier IN ('stale','old')`
(lines 18, 3033). On the candidate chain: `invoices.contact_id` count = 0,
`entity_freshness.freshness_tier` count = 0 (`freshness_tier` exists only on the
`entity_freshness_status` view). The file's own comment at line 3266 records
that the view is the correct source — the guards file contradicts it.

Consequence: the candidate restores the *grant* but the *feature* still raises
for every user. `SelfAudit.tsx` and `ControlAuditHub.tsx` catch and show empty
state, so this is silent, not a crash.

**Fix:** `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_app_rpc_contract_and_anon_closure.sql`
on `d022ab9`. Applied on top of the candidate chain:

```
run_business_health_audit: OK
run_system_health_audit:   OK
```

and privileges remain `f|t|t` for all three functions.

### Defect A — convergence planner crashed on column drift (FIXED on `d022ab9`)

`verify_production_columns.py` emits `"defined_in": null` for a `SCHEMA_DEFECT`
column. The planner fed that null into `MIGRATIONS / name`:

```
TypeError: unsupported operand type(s) for /: 'PosixPath' and 'NoneType'
```

One unrepairable column crashed the whole plan and produced **no apply set** —
the operator would then apply nothing while believing convergence ran. The lazy
`or ""` guard is worse: it silently drops the most serious finding class.

Fixed: `SCHEMA_DEFECT` is surfaced as a `CODE_FIX_REQUIRED` item that no
migration can repair, and `path.relative_to(ROOT)` no longer crashes for the
out-of-tree report paths that `CONV_VERIFY`/`CONV_COLDRIFT` explicitly allow.

Note on the reported 50 columns: the frontend column contract is **861 probes
across 246 tables**, and the committed reports are placeholders
(`target: https://example.supabase.co`, 0 drift). Neither 50 nor the live 16 can
be reconciled without the real probe output. The generator itself is now correct
for both classes.

## 4. Effective-permission and tenant-authorization results

Measured on the candidate chain **after** applying this branch's migration
(`pg_proc` / `has_function_privilege`, plus a runtime call):

| Actor | run_business_health_audit | run_system_health_audit | enforce_approval |
|---|---|---|---|
| `anon` | denied (permission denied) | denied | denied |
| authenticated non-member | refused — `Not authorized` | refused | refused |
| authenticated member | **OK** | **OK** | OK |
| `service_role` | allowed | allowed | allowed |

Denial for `anon` is enforced at the function boundary, not merely by the grant,
so a grant drift alone cannot reopen it. Membership is enforced inside the body
via `assert_business_access()` + the `get_current_staff()` guard, which the fix
preserves verbatim.

**Idempotency:** migration applied 3× consecutively, exit 0 each time. Every
privilege statement is guarded with `to_regprocedure()` so naming a function
absent on a given database skips instead of aborting the apply — the failure mode
that breaks the sibling closure file (it aborts at statement 3 on
`apply_verified_paddle_lifecycle`, confirmed absent from production, and never
reaches its remaining revokes).

**Negative controls, both fire:**
- reinstate the closure revoke → `45_app_rpc_authorization_contract.sql` FAILs (exit 3)
- reinstate the broken body → FAILs with `column i.contact_id does not exist`
- revert the planner null guard → reproduces the exact `TypeError`

## 5. Rehearsal limitations and recovery evidence

**The existing rehearsal is trustworthy for exactly one thing and invalid for
the rest.** `automation-c/migration-rehearsal-2026-10-26` (`c2f6694`) records
steps 1–3 as **BLOCKED — no database in sandbox**, with only scope-match and
negative controls passing. So prior "migration verified" claims rest on static
analysis, not execution.

What this session adds is the missing execution evidence, on a disposable
`postgres:15` with `ON_ERROR_STOP=1`:

| Rehearsal step | Prior | Now |
|---|---|---|
| Full chain apply | BLOCKED | **PASS** — 507/507 candidate, 467/467 branch |
| Idempotency replay | BLOCKED | **PASS** — 3× exit 0 |
| Missing-object / drift | PARTIAL | **PASS** — runtime RPC calls |
| Privileges | PARTIAL | **PASS** — effective matrix + runtime |
| Scope match | PASS | PASS |
| Negative controls | PASS | PASS — 3 controls fire |

**Distinctness kept:** schema checks (columns/tables exist), privilege checks
(`has_function_privilege`), migration checks (apply/idempotency), and
data-content checks (runtime RPC results) are reported separately, never merged.

**What is NOT trustworthy from this rehearsal:** the fixture uses the CI shim
(`ci_shim.sql`), so Supabase-managed schemas, live ACLs, existing rows, and the
`auth` schema's real shape are approximated. Any production difference is
recorded as a difference, never classified as a defect or as safe, without a
separate probe.

**Recovery:** no production contact was made, so no recovery was needed. The
disposable database is dropped on teardown. The convergence path keeps its
documented fail-closed recovery (backup dump + `sha256sum --check`, append-only
ledger, validator exit-nonzero on unapproved/hash-changed plans).

## 6. Remaining blockers

| # | Blocker | Exact action | Who |
|---|---|---|---|
| 1 | **Defect C on the candidate** — `integrate/pre-ads-authz-closeout` still has broken audit bodies | cherry-pick `d022ab9`'s migration onto the candidate | Dev 1 |
| 2 | **33-vs-34 migration discrepancy** | identify the artifact behind it; no 33/34 plan exists in this repo | Dev 1 |
| 3 | **`20261025000000_frontend_contract_column_repair.sql` absent** | it exists on no branch and in no plan/approval/runbook; confirm it is not a phantom. The real production drift (16 columns + 1 table) IS covered by the approved 13-migration set | Dev 1 |
| 4 | **`SUPABASE_DB_URL` for live apply** | apply the approved 13-migration set | owner |
| 5 | **Production drift** (measured read-only): `comment_attachments` missing; 16 columns missing; `save_meeting_decision` 3-arg vs 4-arg; `transition_demand` 3-arg | cleared by #4 | owner |
| 6 | **HR staff privacy (COL-03)** — production has `authenticated` SELECT on `date_of_birth`, `emergency_contact`, `deactivation_reason`; the fix migration is committed but unapplied. Candidate chain measures `f` for all three, `phone=t` (intentional) | cleared by #4 | owner |
| 7 | **Production is ahead of main** — 480 applied vs 466 files; live `schema_migrations` latest `20261014134115`. The chain is not a clean superset of production | reconcile before apply | Dev 1 + owner |
| 8 | **CI runner allocation** | account-level Actions quota; re-run `runner-probe.yml` after it resets | owner |

## 7. Recommendation

**NOT ready for independent audit yet — one integration step away.**

The database/security workstream is internally complete and evidenced: both
briefed defects are fixed and negative-controlled, a third (Defect C) was found
by executing the candidate rather than reading it, the effective-permission
matrix is proven at the function boundary, and the rehearsal gap that made prior
claims unverifiable is now closed with execution evidence.

It is not audit-ready because the fixes live on `d022ab9`, which is *not* the
recommended candidate. Auditing either one alone would certify an incomplete
artifact: the candidate has the grant but raises at runtime; this branch has the
fix but a 466-migration chain.

**Ready for audit the moment Dev 1 cherry-picks the migration onto
`integrate/pre-ads-authz-closeout`** and the combined SHA is re-rehearsed.

## Evidence index

- Fix: `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_app_rpc_contract_and_anon_closure.sql`
- Contract test: `tests/database/45_app_rpc_authorization_contract.sql` (8 assertions)
- Planner test: `tests/frontend/lib/convergenceColumnDrift.test.ts` (4 tests)
- CI wiring: `scripts/verify-local-ci.sh`, `.github/workflows/ci.yml`
- Verified on `d022ab9`: tsc 0 · unit 1376/1376 (148 files) · governance RELEASE
  APPROVED (P0–P4 = 0) · manifest deterministic · 32/32 gate DB suites pass ·
  467/467 branch chain · 507/507 candidate chain
- Rehearsal it supersedes: `docs/operations/MIGRATION_REHEARSAL_2026-10-26.md`

---

_This handoff was produced by an AI agent (OpenHands, acting as AI Developer 2)
on behalf of the release owner. It contains no customer data and no secrets._
