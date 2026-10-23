# CL-53 — Contract-scope disposition

**Status: OPEN (P0). The three live defects are FIXED and verified; the scope question stays open.**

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

All three are the same defect class: **a deployed function reads a table (or a
column) that does not exist.** Measured, there were **three** such functions,
not one. The third was found only after the classifier was made
signature-aware — see "Why the third was missed" below.

```
my_context()                        ->  department_members    (unguarded)
my_context()                        ->  reporting_structure   (unguarded)
get_org_chart()                     ->  reporting_structure   (unguarded)
get_org_chart(p_business_id uuid)   ->  reporting_channels.staff_id   (absent COLUMN)
                                        reporting_assignments         (PHANTOM table)
                                        staff.level                   (absent COLUMN)
```

`my_context` is called from `src/lib/personalExperience.ts` (via
`usePersonalContext`). The zero-arg `get_org_chart` is called from
`src/pages/Organogram.tsx`. Neither has a `to_regclass` guard or an `EXCEPTION`
handler, so each raises `42P01` rather than returning a partial result. Both
consumers swallow the error (`if (error) return null`; an unchecked `.rpc()`),
so the failure was silent: the personal context strip and the organogram both
rendered **empty**.

The zero-arg `get_org_chart` is the more user-visible of the two — it is the
organogram, and it is **frontend-referenced**, so it also appears in the CL-12
verifier scope.

The tenant-scoped `get_org_chart(p_business_id uuid)` is a **different failure
mode**: not a missing table but a non-existent *column*
(`reporting_channels.staff_id`, which migration 023 never creates) and a
*phantom* table (`reporting_assignments`, which **no migration in the chain
creates** — it is not even a contract object). It is deployed and it raised
`column rc.staff_id does not exist` on first call by a member. No caller passes
an argument today, so it is latent rather than user-visible, but it is live and
any business-scoped caller would hit it immediately.

### Why the third was missed

`supabase/contract/live_functions.txt` recorded function **names only**, and the
liveness filter was `d["function"] in LIVE_FUNCTIONS`. A name-only verdict
conflates overloads, so `get_org_chart` read as "live" for **both** signatures
when only the one-arg overload is deployed. The probe also sent the *first*
signature's parameter names, which is what made the conflation possible.

Fixed on both sides, and the fix is what surfaced the defect:

- `scripts/probe_live_functions.sh` now probes **every** signature and writes
  `name(args)` lines, so liveness is per-overload.
- `scripts/classify_contract_scope.py` gained `is_live(name, args)`, which
  requires the specific overload to be live when the artifact pins signatures,
  and groups `CREATE OR REPLACE` by signature (a later definition replaces only
  the *same* signature — taking the last body across all overloads let a
  zero-arg body stand in for the one-arg one).
- The artifact now records `get_org_chart(p_business_id uuid)` and **not**
  `get_org_chart()`, which is direct evidence that the overload Organogram calls
  is absent live (`PGRST202`).

### The fix

`supabase/migrations/zzzz…z_org_context_tolerate_absent_tables.sql` (47 leading
z's — it must sort **after** `zzzzzzzzzz_reconcile_broken_zero_arg_membership_guards.sql`,
which redefines `get_org_chart`; a timestamped file would be overwritten by it).

Both functions contribute the optional org blocks only when the table exists,
using the pattern already in the chain (`20261008200500_shadowed_column_repair.sql`
guards `inventory_categories` the same way). Everything else in the context is
still assembled.

The tenant-scoped overload is repaired differently, because its defect is a bad
*read*, not a missing table: it now derives `reports_to` from the canonical
`reporting_structure.manager_id` (exactly as the zero-arg overload does) and
tolerates that table's absence. Its **return shape is left byte-identical**
(`name`/`job_title`/`reports_to`), so an unknown caller cannot be broken by the
repair — only the reads change. The `reporting_assignments` join is removed
outright: it referenced a table no migration creates, so there was nothing
correct to join to.

Deliberately avoided:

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
| `tests/database/30_org_context_absent_table_tolerance.sql` | **PASS 7/7** |
| — negative control, zero-arg (pre-fix body reinstalled) | raises `relation "reporting_structure" does not exist` |
| — negative control, one-arg (generator body reinstalled) | raises `column rc.staff_id does not exist` |
| — non-member refusal preserved | raises `Unauthorized` |
| Classifier live impact | **3 → 0** |
| Real suite runner discovery | `ok 30_org_context_absent_table_tolerance` |

The suite's two negative controls are the point: with the pre-fix definitions
reinstalled it fails, so it demonstrably would have caught both original
defects. The one-arg control covers a *different* failure mode (absent column +
phantom table) than the zero-arg one (absent table), so neither control stands
in for the other.

Verified not-broken in the same pass, correcting three false positives from the
first analysis:

- `cost_governor` reads `customer_cost_ledger` / `provider_cost_catalog`, but
  `20260910230000_harden_legacy_governance_rpc_contracts.sql` redefines it as a
  membership-gated stub that no longer touches them. Resolving the **winning**
  definition matters.
- `log_platform_error` reads `platform_error_ingest_limits` inside a
  `BEGIN … EXCEPTION` block, so it degrades rather than raises.

And one that only the signature-aware classifier can classify correctly, which is
why the correction mattered:

- `update_user_engagement` is **live**, and `user_engagement` (the table its
  repo definition reads) is **absent**. That looks like a fourth live defect
  until the signature is checked: the deployed overload is
  `(uuid, text, text, integer)` — the 4-arg compatibility function from
  `20260902084834_fix_update_user_engagement_rpc_call.sql`, which delegates to
  `record_analytics_event` and never touches `user_engagement`. The 5-arg body
  that *does* read the table (`037_analytics_events_system.sql`) is **not
  deployed**, and 037 is not in the reviewed apply set either, so applying the
  set does not introduce it. `src/lib/eventTracker.ts:124` calls the 4-arg shape.
  A name-only verdict cannot express this; `is_live(name, args)` can.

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
| Live defect | 3 | **FIXED** | `my_context`, `get_org_chart()` and `get_org_chart(uuid)` were deployed and raising; all three fixed and regression-locked |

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

1. **Now (engineering, no product decision):** give `my_context` and both
   `get_org_chart` overloads the same tolerance the rest of the codebase uses —
   `to_regclass` guards around the `reporting_structure` and `department_members`
   reads, and removal of the phantom `reporting_assignments` join — so each
   returns a result instead of raising. **DONE** — `zzz…z_org_context_tolerate_absent_tables.sql`;
   the classifier now exits **0** with `live impact 0`.
2. **Then (product decision):** classify the 42 deferred objects as
   *restore* or *retire*. **Engineering determination recorded** in
   `CL53_DISPOSITIONS.json` (generated by `scripts/record_cl53_dispositions.py`):
   11 `RESTORE_PAIRED`, 31 `RETIRE_SAFE`, every row `owner_decision: PENDING`.
   The product decision per row is still outstanding — recording it as PENDING is
   deliberate, so nothing is silently retired or restored.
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
python3 scripts/record_cl53_dispositions.py   # disposition record, no network
```

Exit code **0** means no live defect is unresolved. It is currently 0: the three
live defects (`my_context`, both `get_org_chart` overloads reading absent tables)
are fixed and verified with a negative control
(`tests/database/30_org_context_absent_table_tolerance.sql`, 4/4). **A 0 exit
code is not CL-53 closure** — it means nothing live is broken by the absences.
The remaining question is the product disposition of the 42 deferred objects,
which the exit code cannot express.
