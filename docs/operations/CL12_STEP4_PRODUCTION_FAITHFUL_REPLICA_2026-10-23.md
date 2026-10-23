# CL-12 step 4 — production-faithful replica, and what applying the plan actually does

**Baseline:** `release/pre-ads-combined` (PR #610) @ `a2caa33` · **Production writes: 0** · **No approval regenerated**

Step 4 required a production-faithful replica rather than a hand-built fixture,
because a rehearsal on an approximated database cannot certify a plan for the
real one. One was built, from a read-only production dump, and the full reviewed
plan was then applied to it. The result changes the certification verdict.

## The replica, and its fidelity

Built from `pg_dump --schema-only` against production (read-only; 79,821 lines,
1,653 GRANT statements, **zero data rows** — verified `COPY`+`INSERT` = 0), then
loaded into `postgres:17` with the Supabase role surface, `auth`/`extensions`/
`storage` schemas, the `auth.uid()`/`auth.jwt()`/`auth.role()` shims, and
postgis + pgcrypto + pg_trgm + uuid-ossp.

| measure | replica | production |
|---|---|---|
| tables | **537** | 537 |
| functions | **655** | 655 |
| policies | 1,291 | 1,295 |

**Fidelity is proven by behaviour, not by counts.** The replica reproduces
production's drift exactly: all **43 of 43** missing tables are absent, and
**0** are unexpectedly present. That is the property the rehearsal needs — the
replica starts from the same broken state production is in.

## Independent confirmation of the drift (second method)

The production dump corroborates the REST-probe report by a different route:
**95 of the 100** live-missing objects are named nowhere in the production schema
dump. Two independent methods — PostgREST probing and `pg_dump` — agree that the
objects are genuinely absent, so the drift is not a probing artefact.

## The decisive result: applying the full reviewed plan does NOT converge

The regenerated 58-file plan was applied to the faithful replica:

```
applied: 32    aborted: 25    (of 57 files present in the tree)
objects recovered: 46/100     still missing: 54  (33 tables, 20 functions, 1 view)
```

Applying the complete plan leaves **54 of the 100 objects unrestored**. The plan
is therefore not sufficient to close the drift it exists to close, even on the
branch chosen to make it complete.

### The aborts are not benign

`ON_ERROR_STOP=1` is correct — a migration that aborts must not be recorded as
applied. But the consequence is that every statement after the abort point in
that file never runs. `998_create_all_missing_tables.sql`, which creates a large
share of the missing tables, aborts on its first `category_id` reference
(`column "category_id" does not exist`), so its entire remainder is skipped. The
same shape applies to `038`, `039`, `040` and others, whose abort points are
`already exists` errors on indexes and policies.

### The plan mis-classifies the hazard

Of the 25 aborting files:

- **7 are classified `replay_safety: SAFE`** with the reason *"additive/idempotent
  (CREATE OR REPLACE / IF NOT EXISTS / ALTER ADD COLUMN)"* — including
  `109_event_catalog_completion_and_repairs.sql`, `zz_rpc_role_authorization_closure.sql`,
  and four `zzz…` closures. Each of those seven aborted on the production-faithful
  replica. The classifier reads for idempotent *keywords*; it does not account for
  a statement that is idempotent in form but aborts on a **precondition the live
  database does not meet** (an existing index/policy/constraint that the file
  assumes it created).
- **13 are `NEEDS_REVIEW`**, 5 are not plan items at all.
- **0 of the 25 are declared upgrade hazards** (`upgrade_hazard_migrations: 1`
  in the summary names none of them).

So the plan's own safety labelling does not predict the outcome of applying it to
a production-faithful database. A reviewer reading `SAFE` would expect those
seven to apply.

## Positive catalog gate — cannot be reached

The negative control (gate against the unfixed replica) correctly fails on the
first missing signature. The **positive** result — gate passing after apply — is
**unattainable**, because the apply does not restore the objects the gate checks.
This is the substantive answer to the "did the gate ever pass positively?"
question: not on a production-faithful database with this plan.

## Consequence for certification

The three-dimension verdict from step 3 stands, with dimension 2 now quantified
against a faithful baseline rather than inferred:

| dimension | status |
|---|---|
| 1 definition completeness | PASS (100/100 in-tree) |
| 2 plan completeness | **FAIL — 21/100 covered; applying it recovers 46/100 and leaves 54** |
| 3 privilege posture | **FAIL — deny-all closure absent; 998 blanket grant still planned** |

**The package is not certifiable, and the reason is now mechanical rather than
procedural:** the migrations in the plan abort against production's actual state,
and the plan neither predicts nor declares that.

## Required before a further certification attempt

1. **Make the aborting migrations replay-safe against the live state** — guard the
   index/policy/constraint creations the way the closures already do
   (`DROP … IF EXISTS` / existence-checked `DO` blocks), rather than relying on
   `IF NOT EXISTS` keyword form.
2. **Repair the `replay_safety` classifier** so a file whose idempotent statements
   depend on preconditions it does not itself establish is not labelled `SAFE`.
   The current classifier produced 7 false `SAFE` labels on files that abort.
3. **Include the deny-all privilege closure by explicit rule**, and assert its
   presence whenever a blanket-grant migration is in the plan.
4. **Reconcile #604's two later definition-bearing migrations** before regenerating,
   or the regenerated plan is computed against an incomplete tree.
5. **Re-run the gate positively** on the faithful replica after 1–4; only then is
   the plan certified.

## Method note — why the fixture could not have found this

The earlier 13-table fixture was hand-built and already in the correct target
state; applying the plan to it could only succeed. The abort behaviour appears
**only** when the migrations meet the real database's existing indexes, policies
and column shapes. This is the same class as the documented rule that an upgrade
failure "only appears on an upgrade, never on a fresh database" — and it is why
the owner's insistence on a production-faithful replica was correct.

## Limitations

- The replica lacks 4 policies and the `storage.objects`/`storage.buckets`
  relations, so migrations touching the storage schema abort there. That is a
  replica gap, not a production finding, and it is reported as such — 2 of the 25
  aborts (`037`, `054`) are attributable to it rather than to a real hazard.
- 1 of the 58 plan files was not present in the tree under test and was not
  applied; it is named in the apply log.
- No migration was applied to production. The approval hash was not regenerated.
