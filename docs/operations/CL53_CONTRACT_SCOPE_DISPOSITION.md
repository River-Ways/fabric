# CL-53 — Contract-scope disposition

**Status: OPEN (P0). The two live defects are FIXED and verified; the scope question stays open.**

This document answers CL-53 with measurement instead of assertion: which
canonical-contract objects the reviewed apply set restores, which remain absent
afterwards, and whether anything currently depends on the remainder.

Evidence is machine-readable and reproducible:

| Artifact | What it is |
| --- | --- |
| `docs/operations/CL53_CONTRACT_SCOPE_CLASSIFICATION.json` | the classification (generated) |
| `scripts/probe_full_contract_catalog.py` | measures every contract table/view live |
| `scripts/probe_live_functions.sh` | records which contract functions exist live |
| `supabase/contract/live_functions.txt` | that record, as committed evidence |
| `scripts/classify_contract_scope.py` | joins the two into the disposition |

Measured 2026-10-16 against `app.avenize.com` with the publishable key (read-only;
RLS is the boundary). **No production writes.**

## The measured gap

`verify_production_contract.py` probes the objects the **frontend references**.
That is the right scope for "is the app broken?", and it is why CL-12 recorded
18 missing objects. It is the wrong scope for "has production converged to the
canonical contract?", because an object can be absent and invisible to it.

Probing **every** contract table and view changes the picture:

| Measurement | Count |
| --- | --- |
| contract tables + views probed | 549 |
| **absent in production** | **44** |
| absent *and* frontend-referenced | 1 (`comment_attachments`) |
| absent and not frontend-referenced | 43 |
| absent contract functions (frontend-referenced) | 17 |
| **absent contract objects, total measured** | **61** |

None of the 44 is created by the reviewed 31-migration set except two, so
**42 tables/views stay absent after the set is applied.** The set repairs the
measured *drift* (18 objects + column drift + signature drift); it is not a
contract-convergence package, and the PR body now says so.

## Why the 44 are absent: partial application, not revocation

An object that is present but unreadable answers `401`. An object that does not
exist answers `PGRST205` / "in the schema cache". All 44 answer the latter, so
they are genuinely absent — not revoked. Confirmed on the four the review named
(`feature_adoption`, `budget_allocations`, `api_usage`, `analytics_summary`):
each returns `PGRST205`, and `security_audit_log` likewise.

They are absent because their defining migrations are **partially applied** —
some objects from each landed, others did not:

| Migration | present | absent |
| --- | --- | --- |
| `039_operations_backbone.sql` | 24 | 13 |
| `023_company_home_blocks.sql` | 4 | 5 |
| `038_critical_infrastructure.sql` | 10 | 4 |
| `040_payments_email_whatsapp.sql` | 7 | 4 |
| `037_analytics_events_system.sql` | 1 | 3 |

No migration in the tree drops any of them, so this is not deliberate removal.

## What the set restores, and what it does not

| | |
| --- | --- |
| restores | `comment_attachments`, `security_audit_log` |
| does not restore | **42** |

Of the 42 that remain absent:

| Impact | Count | Meaning |
| --- | --- | --- |
| `NO_CURRENT_CONSUMER` | 30 | no app, edge-function or live-function reference |
| `DORMANT` | 10 | an unguarded function-body reference exists, but **that function is itself absent live** — so nothing can reach the read |
| `LIVE_DEFECT` | **2** | a function that *is* deployed reads the absent object unguarded |

`DORMANT` is not a benign classification and is not treated as healthy: those
functions become live defects the moment the migrations that define them are
applied without the tables. It records only that they cannot currently raise.

## The live defects — FIXED and verified

Both are the same defect: **a deployed function reads a table that does not
exist.** Measured, there were **two** such functions, not one.

```
my_context()      ->  department_members    (unguarded)
my_context()      ->  reporting_structure   (unguarded)
get_org_chart()   ->  reporting_structure   (unguarded)
```

`my_context` is called from `src/lib/personalExperience.ts` (via
`usePersonalContext`). `get_org_chart` is called from `src/pages/Organogram.tsx`.
Neither has a `to_regclass` guard or an `EXCEPTION` handler, so each raises
`42P01` rather than returning a partial result. Both consumers swallow the error
(`if (error) return null`; an unchecked `.rpc()`), so the failure was silent:
the personal context strip and the organogram both rendered **empty**.

`get_org_chart` is the more user-visible of the two — it is the organogram, and
it is **frontend-referenced**, so it also appears in the CL-12 verifier scope.

### The fix

`supabase/migrations/zzzz…z_org_context_tolerate_absent_tables.sql` (47 leading
z's — it must sort **after** `zzzzzzzzzz_reconcile_broken_zero_arg_membership_guards.sql`,
which redefines `get_org_chart`; a timestamped file would be overwritten by it).

Both functions contribute the optional org blocks only when the table exists,
using the pattern already in the chain (`20261008200500_shadowed_column_repair.sql`
guards `inventory_categories` the same way). Everything else in the context is
still assembled. Deliberately avoided:

- **`CASE`** — its branches compile together, so naming an absent table inside a
  `CASE` still raises. Only a runtime `IF` avoids the resolution.
- **`EXCEPTION WHEN others THEN null`** — would also swallow real authorization
  failures and mask a broken resolver.
- **Creating the two tables** — that is the CL-53 scope decision below, not a fix.

Authorization is **unchanged**: a non-member still receives the explicit
`Unauthorized: not a member of this business` raise, so "not a member" stays
distinguishable from "no reporting structure yet".

### Verification (executed, not asserted)

| Check | Result |
| --- | --- |
| Full chain on fresh `postgres:15` | **495/495 apply clean** |
| Migration idempotency (re-apply) | exit 0 |
| `tests/database/30_org_context_absent_table_tolerance.sql` | **PASS 4/4** |
| — negative control (pre-fix body reinstalled) | raises `relation "reporting_structure" does not exist` |
| — non-member refusal preserved | raises `Unauthorized` |
| Classifier live impact | **2 → 0** |
| Real suite runner discovery | `ok 30_org_context_absent_table_tolerance` |

The suite's negative control is the point: with the pre-fix definition
reinstalled it fails, so it demonstrably would have caught the original defect.

Verified not-broken in the same pass, correcting two false positives from the
first analysis:

- `cost_governor` reads `customer_cost_ledger` / `provider_cost_catalog`, but
  `20260910230000_harden_legacy_governance_rpc_contracts.sql` redefines it as a
  membership-gated stub that no longer touches them. Resolving the **winning**
  definition matters.
- `log_platform_error` reads `platform_error_ingest_limits` inside a
  `BEGIN … EXCEPTION` block, so it degrades rather than raises.

## Dependency closure

No migration in the reviewed set hard-depends on an absent object. The apparent
references are a comment and a `to_regclass` guard:

- `zzz…_tenant_rpc_authorization_closure.sql` names `customer_cost_ledger` and
  `usage_meter_monthly` only in prose.
- `20261008200500_shadowed_column_repair.sql` guards `inventory_categories`
  with `IF to_regclass('public.inventory_categories') IS NULL THEN RETURN`.

So the reviewed set applies cleanly; it simply does not restore these objects.

## Disposition

The mandate allows three classifications. Applying them on this evidence:

| Bucket | Objects | Classification | Justification |
| --- | --- | --- | --- |
| Restored by the set | 2 | **IN SCOPE, resolved** | created by the reviewed migrations |
| No current consumer | 30 | **DEFERRED with obligation** | verified zero references in `src/`, `supabase/functions/`, and live function bodies; they are contract objects, so the obligation to restore them stands |
| Dormant dependency | 10 | **DEFERRED with obligation** | as above, plus a latent break the moment their functions are deployed |
| Live defect | 2 | **FIXED** | `my_context` + `get_org_chart` were deployed and raising; both fixed and regression-locked |

The mandate is explicit that a legitimate out-of-scope classification needs
documented product justification, a verified lack of current runtime/security
dependencies, and an explicit future implementation obligation. The 40 deferred
objects have the second and third. They do **not** have the first: a contract
object with no consumer today may be required by a feature that is also
undeployed, and this measurement cannot distinguish "deliberately unused" from
"part of an incomplete rollout". That question is a product decision, not an
engineering one, which is why CL-53 stays **OPEN** rather than being closed by
re-labelling the contract.

**Do not remove these objects from the canonical contract to make a gate green.**
That would convert a measurable gap into an invisible one.

## Recommended closure path

1. **Now (engineering, no product decision):** give `my_context` the same
   tolerance the rest of the codebase uses — `to_regclass` guards around the
   `reporting_structure` and `department_members` reads, so the function returns
   the rest of the object instead of raising. This closes the only live defect.
2. **Then (product decision):** classify the 40 deferred objects as
   *restore* or *retire*. Restore means extending the convergence set (or
   applying the defining migrations in a bounded, rehearsed package). Retire
   means removing them from the canonical contract **with a recorded reason**,
   so the contract and production agree by intent rather than by drift.
3. **Then:** re-run this classifier. A converged production is
   `still_absent_with_live_impact = 0` **and** a recorded disposition for every
   deferred object — not merely a smaller absent count.

## How to reproduce

```bash
eval "$(node scripts/lib/live-bundle-env.mjs)"
python3 scripts/probe_full_contract_catalog.py --json /tmp/full_catalog.json
bash scripts/probe_live_functions.sh
python3 scripts/classify_contract_scope.py --catalog /tmp/full_catalog.json \
    --out docs/operations/CL53_CONTRACT_SCOPE_CLASSIFICATION.json
```

Exit code **1** means a live defect is unresolved, and it is currently 1:
`live_functions.txt` records `my_context` as present, the classifier finds its
unguarded reads, and the gate reports a live defect. That is the gate working —
the defect is real and open, and the exit code is the signal for it.
