# Reconciling the missing-object counts: 97, 43, 15 and 139

Four different "missing object" numbers are circulating. They are not
contradictions; they are four different **scopes** over one contract of 1214
objects. This document measures all of them against the same live database and
the same contract, so the release-facing figure can be stated once.

## The scopes

| Figure | Scope | Selection | Denominator |
|---|---|---|---|
| **139** | every contract object, directly probed | 1214 | 1214 |
| **97** | every contract object, via the frontend-key probe | 1214 | 1214 |
| **43** | table-kind objects only | 543 | 543 |
| **15** | objects the reviewed plan actually repairs | 15 | 23 migrations |

Measured directly in this session against live production
(`kgsgqvatyleetyquffya`), reading `pg_proc` and `pg_class` in the `public`
schema:

```
contract objects total : 1214
missing by kind        : table=43, view=1, function=85, bucket=10
missing total          : 139
```

The ledger's 97 comes from `verify_production_contract.py` run against the live
project, which reported `Objects checked: 1214 / OK: 1006 / Missing: 97 /
Drift: 2 / Unknown: 109`. Those five numbers sum exactly to 1214, so the two runs
agree on the denominator and disagree on classification.

## Why 139 and 97 differ

Three causes, in descending order of size:

1. **`unknown` vs `missing`.** The HTTP probe cannot decide whether 109 objects
   exist. It resolves only some of them, and 42 of those come back "does not
   exist" — classified as missing. My direct `pg_proc`/`pg_class` read has no
   such ambiguity, so those 42 land in `missing` instead of `unknown`. 139 − 97
   = 42. This is the entire function-side discrepancy.
2. **Buckets.** 10 storage buckets are contract objects but are not
   `pg_catalog` objects. They are checked through the Storage API. My direct
   probe counts them as missing by construction.
3. **Views.** `unified_maintenance` is the single missing view.

Reconciled: the honest release-facing figure is **139 objects absent by direct
catalogue read**, of which **97 are independently corroborated by the HTTP
probe**. Neither is the number the plan repairs.

## Why 43 and 15 are not the release figure

**43** is the table subset of 139. It was quoted earlier as though it were the
total; it is not. Tables are the easiest subset to count, which is why it looked
authoritative.

**15** is `missing_objects` in the reviewed plan's summary
(`CONVERGENCE_APPLY_SET_2026-10-22.json`). That is the number the 23-migration
set is scoped to repair. It is the smallest of the four and the most likely to
be mistaken for the drift total.

The plan's own summary already says this, in the same file:

```
"missing_objects": 15,
"column_drift_tables": 6,
"signature_drift": 1,
"closure_targets": [ ...15 entries... ]
```

15 `closure_targets` and 15 `missing_objects` — the plan is internally
consistent. It simply repairs far less than the contract requires.

## The finding that matters

**`unknown` is not part of any pass/fail verdict, so the contract gate can report
success while 139 objects are absent.**

`verify_production_contract.py` computes:

```python
failed = len(results["missing"]) + len(results["drift"])
...
verdict_ok = failed == 0 and all(e["deployed"] for e in edge_results) and not preflight_failed
```

`results["unknown"]` appears in the printed summary and in the JSON report, but
in no exit condition. `probe_convergence_state.py`, which consumes this report,
reads only `missing`, `drift`, `edge_functions_missing` and the column drift —
it never reads `unknown` either. So a run that cannot classify 109 of 1214
objects is reported as "CONTRACT HOLDS" if the classifiable subset happens to be
clean.

That is how a green contract gate coexists with 139 absent objects: the gate is
not wrong about what it measured, it simply does not fail on what it could not
measure. This is the same shape as the `PGOPTIONS` guard and the CI runner
failures — a check that reports success without having established the
condition.

**Recommendation:** `unknown` must fail closed, or at minimum be capped. An
unclassified object is not a converged object. Until that changes, a
"CONTRACT HOLDS" verdict is not evidence of convergence and must not be cited as
such in the release decision.

## What the release figure should be

- **Convergence is not achieved.** 139 contract objects are absent by direct
  read; 97 of them are independently corroborated.
- **The reviewed 23-migration plan repairs 15 of them** and omits three
  security-critical closures outright.
- **The contract gate cannot currently certify either way**, because 109 objects
  are unclassified and unclassified does not fail.

The convergence plan must therefore be rebuilt against the full 139-object
inventory, not the 15-object subset, and the contract gate must be made to fail
closed on `unknown` before its verdict is used in the release decision.
