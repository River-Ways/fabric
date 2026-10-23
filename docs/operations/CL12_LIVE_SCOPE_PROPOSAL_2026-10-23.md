# CL-12: live-scope proof before approval of any production convergence plan

**Status: DRAFT PROPOSAL — NOT AN APPROVED MIGRATION PACKAGE.**  
**Project:** Avenize Supabase `kgsgqvatyleetyquffya` (never Valoria).  
**Source candidate:** `reconcile/pre-ads-final-certification` at `a363287574c45beaeae7f923ddb9fae15310acdb` (PR #594).  
**Plan at inspection:** `supabase/contract/convergence_plan.json`, GitHub blob `b88afd75d114da7dcd54332bada05ef61b296c0e`, **30 files**.  
**Approved snapshot at inspection:** GitHub blob `1cb5ad9251382c7a836f0d304d82e26c3d165494`, **30 files**.  
**Other branch:** `main` uses a distinct **13-file** plan; PR #602 proposes **31**, and PR #604 changes the SHA-256 of an included tenant-RPC migration. None is substitutable for another without fresh review.

## The defect

The current PR #594 plan states `summary.missing_objects=18`, `summary.signature_drift=1`. A fresh live REST probe reported **100 missing objects, 2 signature drifts, 16 column drifts, one missing Edge Function and 109 UNKNOWN/UNREACHABLE objects**. That puts the previous scope approval and any rehearsal using its report into question.

A separate read-only comparison of the exact PR #594 `production_contract.json` against *live PostgreSQL catalogs* (not HTTP status codes) found these name/type absences:

| Manifest kind | Manifest entries | Missing live |
|---|---:|---:|
| Public tables | 543 | **43** |
| Public views | 6 | **1** |
| Public functions | 658 | **88** |
| **Total** | **1,207** | **132** |

These 132 are **catalog differences, not 132 authorized production repairs**. A function-name comparison does not detect overload signature differences. Some manifest objects may be intentionally dropped later in the canonical chain even if the current empty `governance/intentionally-absent.json` fails to record them. A canonical definer is not proof a migration may safely be replayed into a partially deployed database.

Among these 132, only 26 objects have the contract's **canonical `defined_in` filename** in the 30-file candidate; **106** name/type absences point to **38 different canonical defining files outside it**. Those 106 are **triage candidates**, not a mathematically proven post-apply deficit: a later reviewed repair may define an object originally introduced elsewhere, and some contract entries may be stale.

The original live REST result's **100/18 = 82 difference** likewise indicates a serious outdated scope but cannot alone prove that exactly 82 objects would remain absent after applying all 30. The verified defect is **lack of an object-by-object, post-apply coverage proof**. Direct PostgreSQL catalog measurement offers a path to classify some of the 109 HTTP-unreachable results without broadening publishable-key privileges.

Nine user-supplied public-API 404/PGRST202 results were independently cross-checked using read-only live catalogs (five missing relations and four missing function names).

## Non-interchangeable artifacts

1. `reconcile/pre-ads-final-certification` candidate: reviewed plan **30** (source of truth for that exact branch only).
2. Its `docs/operations/PRODUCTION_DB_CONVERGENCE_RUNBOOK.md` still describes **23** files (independently inspected; stale).
3. The separate `CONVERGENCE_APPLY_SET_2026-10-22.json` has been reported as **23** files and 73 commits stale; its exact path/blob was **not located during this review**, so its contents must be reverified before citing it as an executable artifact.
4. `main` has **13**; draft PR #602 has **31**; a regenerated **58-file** proposal is reported but **not retained or approved**.
5. No runbook instructions, copied manifests or historical file counts authorize a database apply. Exactly one full commit SHA, reviewed manifest with per-file SHA-256, target project, and environment must be recorded on *each* rehearsal report.

## Required next actions — ordered and gated

1. Capture two complete, fresh, **read-only** live inventories: public contract objects/signatures and columns from `pg_catalog`, and required Edge Function deployment inventory. Record `pg_version`, project ID, source commit, UTC capture time, and methods; mark unknowns individually. Do **not** assert `--allow-unreachable` equals a PASS.
2. Generate a **proposed** 58-or-more candidate from these inventories into new temporary files, **not** the existing `convergence_plan.json` / `convergence_plan.approved.json`. For each missing object, record current kind, full signature where applicable, canonical definer, alternative forward repair (if any), target and pre-existing dependency, and deploy safety classification.
3. Review all 28 reported additional migrations **individually** for destructive DDL, unexpected ACL/role changes, security-definer semantics, legacy cross-tenant guards, existing columns, data backfill, extension requirements, and performance/locks. Automatically including missing canonical definers is **prohibited**. Confirm four newly unresolved SQL-language reads.
4. Reconcile all runbooks and apply-set artifacts to a single branch/manifest; archive prior counts as historical, never as executable approval. Integrate PR #602's audit writer, #604's strict membership protection, and the finance-invoice P0 repair **before** finalizing migration hashes.
5. Run `python3 scripts/check_convergence_scope_coverage.py --verification /secure/live-verification.json --plan /tmp/proposed-convergence-plan.json --project-ref kgsgqvatyleetyquffya`. This fails on stale plan items, signature drift, unknown probes and missing Edge Functions. **This check alone cannot certify migration safety or coverage after apply**, and presently is not wired to production apply.
6. Rehearse the **exact proposed package** on a populated, PostGIS-capable PostgreSQL 17 replica that matches production **ACLs, roles, RLS policies, triggers, extensions and business data**. Apply one transaction per migration, do not suppress `ON_ERROR_STOP`; verify zero post-apply missing required objects and signature/column drift, actual tenant denial, invoice posting, audit writes and rollback.
7. Demonstrate CL-21 encrypted independent backup **and isolated restore**, preserve custody references, then obtain separately recorded owner approval for a precisely identified production-write window. Payment verification remains last.

## Strict acceptance boundaries

A green `validate_convergence_plan.py` establishes *pinned-file consistency*, **not** complete production scope. A green `psql` session establishes *successful statements*, **not** required contract convergence. A green RLS flag is not isolation until authenticated, table-granted own-tenant access works and cross-tenant access is denied by RLS.

**CL-12 remains OPEN — P0; CL-21 remains OPEN — P1; paid-ads remains NO-GO.** This proposal has not applied migrations, run production DDL/DML, changed GitHub release branches or authorized a payment.
