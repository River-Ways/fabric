# Convergence apply set — SUPERSEDED

This dated snapshot is **superseded** by the generated runbook:

**→ [`CONVERGENCE_APPLY_SET_RUNBOOK.md`](./CONVERGENCE_APPLY_SET_RUNBOOK.md)**

## Why this stub exists

This file declared `supabase/contract/convergence_plan.json` to be its source of
truth ("regenerate, do not hand-edit") but **no generator was ever committed**, so
it drifted into a hand-maintained document wearing a generated label.

It described a **23**-migration set while the plan held **31**. The eight omitted
migrations were the combined pre-ads security package (`#602` pre-auth audit
writer + `#604` strict tenant authorization), including:

- `zzzzzzzzzzzzzzzzzzzzzzzzzz_security_audit_integrity.sql`
- `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_payments_ledger_column_closure.sql`

An operator following this document would have applied 8 fewer migrations than
were reviewed and approved — a correctness hazard, not a cosmetic one.

## What replaced it

`scripts/generate_apply_set_runbook.py` generates the runbook from the plan and
**measures** the destructive-DDL audit rather than asserting it. DB-dependent
evidence is emitted as a named command, never invented.

Guards now in place:

```
python3 scripts/generate_apply_set_runbook.py            # regenerate
python3 scripts/generate_apply_set_runbook.py --check    # exit 1 if stale
python3 scripts/validate_convergence_plan.py             # rc=12 on a stale summary
```

Recorded as **CL-52** (approval-summary invariant) and **CL-53** (scope) in
`docs/operations/CLOSURE_LEDGER_2026-10-16.md`.
