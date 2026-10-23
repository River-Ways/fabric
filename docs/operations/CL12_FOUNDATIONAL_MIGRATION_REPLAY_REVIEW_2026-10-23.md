# CL-12 — foundational migration replay-risk review

**Status:** DRAFT SOURCE REVIEW; **not** permission to apply a migration or reapprove the convergence manifest.  
**Target:** Avenize `kgsgqvatyleetyquffya` (PostgreSQL 17), **not Valoria**.  
**Reference candidate:** `reconcile/pre-ads-final-certification` @ `a363287574c45beaeae7f923ddb9fae15310acdb` (PR #594; 30-file approved scope now withdrawn).  
**Decision:** **Prefer narrowly scoped forward repairs. Do not replay an entire older foundational migration merely because one missing object was originally defined inside it.**

## Corrected identity coverage, measured in the owner's fresh report

| Object type | Required MISSING | Covered by prior 30 | Uncovered |
|---|---:|---:|---:|
| Function | 56 | 18 | 38 |
| Table | 43 | 2 | 41 |
| View | 1 | 0 | 1 |
| **Total** | **100** | **20** | **80** |

Thus the 30-file candidate has **20% identity coverage**, not 18% and not an inferred 82-object gap. The separately regenerated **58-file proposal** is reported as **100/100 identity coverage**. These counts come from the owner's post-parsing identity report, **not from executing either candidate in a replica**; the exact regenerated proposal and its per-object result have not been saved to this PR.

The separate **109 REST `UNREACHABLE`** entries are **99 functions plus 10 Storage buckets**, *not* confirmed absent. The REST probe lacks visibility into function-only or privileged entrypoints and Storage administration. Resolve these with read-only `pg_proc` (including argument identity) and `storage.buckets` inventory; do not merge them with the required 100. A different independent pg_catalog *name/type* comparison of the broader 1,207-object contract returned 132 differences; its population/method differs from the confirmed REST MISSING group, so these figures are not interchangeable and require a normalized, typed reconciliation.

## Initial high-impact source review — 10 independently inspected files

These are **ten named sources inspected in this review**, not a claimed complete listing of the **24** defining migrations that the owner's 80-object coverage report links to. The other 14 names and exact object assignments must come from that report, not be guessed from broad catalog gaps.

| Original migration (reference-branch Git blob prefix) | Observed whole-file side effects / hazards | Proposed disposition |
|---|---|---|
| `023_company_home_blocks.sql` (`9820e741`) | Bare `CREATE TABLE company_home_blocks` and `CREATE TABLE home_block_comments` (not `IF NOT EXISTS`); policy DDL and triggers in same file | **EXTRACT**, do not replay on existing production tables |
| `031_business_infrastructure.sql` (`f7d0e3fc`) | Many business and financial tables, multiple `DROP POLICY IF EXISTS` / redefinitions and grants | **EXTRACT**, retain current policy/ACL boundaries |
| `037_analytics_events_system.sql` (`6170a4c8`) | Adds analytics tables/functions, updates engagement data, adds triggers and policies | **EXTRACT**, no analytics data backfill by inference |
| `038_critical_infrastructure.sql` (`d5947423`) | Recreates audit, exports, search, API and other infrastructure semantics; adds policies and triggers | **EXTRACT**, verify audit sinks and role grants separately |
| `039_operations_backbone.sql` (`b2589c87`) | 1,667 lines, 41 table declarations, 64 `CREATE POLICY` clauses, 18 triggers, many `ALTER TABLE` statements; overlaps existing teams, staff, departments and finance tables | **EXTRACT**, priority high due to many confirmed missing objects |
| `040_payments_email_whatsapp.sql` (`3d20a426`) | Payment gateways/refunds and notification/email/WhatsApp tables together; creates triggers and broad policies including system update paths | **EXTRACT**, critical payment/webhook integrity review |
| `20260824170000_cost_governor.sql` (`f0fec0a9`) | Drops/recreates several policies and includes privileged functions plus GRANT/REVOKE | **EXTRACT**, explicitly test tenant and privilege behavior |
| `998_create_all_missing_tables.sql` (`606a740a`) | `GRANT SELECT,INSERT,UPDATE,DELETE ON ALL TABLES IN SCHEMA public TO authenticated`; `GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated` (source lines 839, 847); widespread policy replacements | **PROHIBIT WHOLE-FILE REPLAY**; isolate missing tables, then grant only reviewed per-object privileges |
| `999_security_fixes.sql` (`861e172c`) | Includes `UPDATE invites SET token_hash = ...` and changes auth/API-key logic as well as audit-table creation | **EXTRACT**, no replay of existing token/backfill paths |
| `zz_rpc_role_authorization_closure.sql` (`2fabf55e`) | Replaces dozens of RPCs and grants/revokes EXECUTE; introduces `is_business_member`/role helper semantics already found broader than the live direct-staff guard | **PROHIBIT WHOLE-FILE REPLAY**, use PR #604 strict closure and individually guarded missing RPC repairs |

All source excerpts and Git blob prefixes above come from the **same pinned PR #594 source lineage**. These dispositions are **preliminary security/safety decisions**, not a signoff on exact per-object repair DDL or dependencies.

### Why a full-file replay is unsafe even when `CREATE ... IF NOT EXISTS` appears safe

`CREATE TABLE IF NOT EXISTS` only reduces duplicate-table errors; it does not reconcile missing columns, enforce current RLS policies, resolve different triggers, or preserve effective grants. A migration containing 25 missing-object definitions may also redefine 20 already-live objects, replace security-definer bodies or relax client privileges. **Replayability is a property of the entire statement sequence in the target environment**, not a filename or one keyword.

Particularly, applying `998` wholesale would regrant `authenticated` EXECUTE on all public functions and CRUD on all public tables. A later intended security closure is **not sufficient reason** to tolerate this temporary or partially committed exposure. It should not enter the release package at all. Similarly, a broad `zz_rpc_role_authorization_closure.sql` replay would risk widening the live authorization rule or replacing validated definitions for unrelated RPCs.

## Gate to finish the remaining 14 source reviews

For **each one of the 80 uncovered identity keys** from the saved fresh report, reviewers must record:

1. `kind`, exact `name`, **full identity args for functions**, original defining migration and exact source SHA.
2. Classification: **MISSING** from pg_catalog/verified runtime surface; never infer MISSING from `UNREACHABLE`. If a canonical manifest entry was intentionally removed from the current full chain, resolve that discrepancy explicitly.
3. A **selected** forward repair SQL file or a carefully justified whole-file replay, plus every table/function/trigger/policy/role modified by that repair, not just the new target object.
4. Pre- and postconditions, existing-table column conflicts, ownership and ACL parity, SECURITY DEFINER role assumptions, RLS cross-tenant tests, default/grant changes, function overloads, DDL dependency ordering, locks, and no invented NOT NULL backfills.
5. A reversible transaction plan for the migration and a data rollback/restore procedure for any nontransactional side effects. If it relies on an unvalidated existing object or platform-only extension, keep **BLOCKED**.
6. SQL tests on **ACL- and PostGIS-faithful populated PG17**, including name/type/identity post-apply comparison against all 100 confirmed missing targets and the separate signature/column-drift targets. Any remaining required object is a hard failure.

### Release boundary

This review is **source-only** and **not a generated replacement for** `convergence_plan.json` or `convergence_plan.approved.json`. Do not silently add 28 migrations to an old approval or drop old ones on intuition. Merge PR #602 audit writer, PR #604 strict authorization, finance invoice/journal actor-ID repairs, and the four unguarded runtime-dependency fixes into one candidate **before** re-pinning. Reconcile `main` 13 / runbook 23 / PR #594 30 / PR #602 31 / proposed 58 by exact ref, full SHA and final tested manifest.

Final gates: zero migration/contract/privilege failures on populated faithful replica; CL-21 encrypted external backup and isolated restore; independent owner production-write approval; live post-apply verification. **Payment last.**

**Decision: CL-12 OPEN P0, CL-21 OPEN P1, paid ads NO-GO. Zero production changes from this review.**
