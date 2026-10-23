# CL-12 — how to repair the `replay_safety` classifier, and three hypotheses disproven

**Baseline:** `release/pre-ads-combined` (PR #610) @ `a2caa33` · **Production writes: 0** · **Plan artifact unmodified**

Step 4 found seven files labelled `replay_safety: SAFE` that abort when the plan
is applied to a production-faithful replica. This records the attempt to repair
the classifier, the three hypotheses tested, and why none was committed.

## The requirement

A `SAFE` label must mean *this file applies without aborting against the live
database*. Today it means *this file uses idempotent keywords*. Those differ
whenever a statement is idempotent in form but depends on a precondition the live
database does not meet.

## Three hypotheses, each disproven by measurement

The seven files were classified with each candidate rule. Detection quality was
measured against the known ground truth — the seven files that actually aborted:

| candidate rule | files caught |
|---|---|
| unguarded `CREATE INDEX` / `CREATE POLICY` | 1 / 7 |
| + unguarded `CREATE TRIGGER` (guarded = a preceding `DROP TRIGGER IF EXISTS`) | **1 / 7** |

The single catch was `zzzzzzzzzzzzzzzzzz_channel_messaging_authorization_closure.sql`.

Why each failed, verified rather than assumed:

- **Policies.** `zzzzzzzzzzzzzzzzzzzzzzzz_rls_policy_closure.sql` has 8
  `CREATE POLICY` statements and **8 matching `DROP POLICY IF EXISTS`** — the
  idiom the closures use. It is genuinely guarded and was already correctly
  classified. My first regex also missed quoted names (`"approval_actions_select_visible"`),
  which I corrected; correcting it still caught nothing new.
- **Triggers.** `109_event_catalog_completion_and_repairs.sql` has 6
  `CREATE TRIGGER` and **all 6 have a matching `DROP TRIGGER IF EXISTS`**. I
  verified this by running the regex directly: 6 creates, 6 drops. The triggers
  are guarded; the abort is caused by something else in the file.
- **Indexes.** `039` and `040` abort on `idx_teams_business` and
  `idx_payment_gateways_business` respectively — but those two files are
  `NEEDS_REVIEW` already, so detecting them changes no label.

**The general lesson: I inferred the abort cause from structural proxies instead
of measuring it.** Each hypothesis was plausible and each was wrong for the
files that mattered. A classifier rule built this way would produce new false
confidence in the opposite direction — labelling guarded files unsafe, or missing
the real cause entirely.

## The surviving hypothesis (stated as a hypothesis, not a fact)

The six files my rules could not explain share one property: they contain
`GRANT` / `REVOKE` / `COMMENT ON` statements. Concretely:

- `zz_rpc_role_authorization_closure.sql` — 14 `REVOKE` + 14 `GRANT`, every one
  of the form `... ON FUNCTION public.<name>` (e.g. `broadcast_notification`,
  `process_business_event`, `enforce_approval`).
- `20260914190000_harden_mass_assignment_column_privileges.sql` — 7 `GRANT`, 3 `REVOKE`, 2 `COMMENT ON`.
- `zzzzzzzzzzzzzzzzzzzzz_org_unit_lifecycle_closure.sql` — 8 `GRANT`, 5 `REVOKE`, 1 `COMMENT ON`.
- `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` — 4 `REVOKE`, 3 `GRANT`.
- `109_event_catalog_completion_and_repairs.sql` — 4 `GRANT` plus guarded triggers.

**Hypothesis:** these abort because `GRANT`/`REVOKE`/`COMMENT ON` reference an
object (or a specific signature) that does not exist on the live database. That
is consistent with the step-3 finding that the closures are absent from the plan
while 998's blanket grant is present: a closure that revokes privileges on a
function which is itself missing cannot apply.

This cannot be turned into a rule from the file alone, because the classifier
receives only a filename. It needs cross-referencing against the missing-object
list — which is available to the planner but not to `classify_migration()` as
currently factored.

## Why nothing was committed

The decisive evidence — the per-file abort message from each of the 25 failures —
was written to `/tmp` inside a container that has since been removed. Without it,
verifying a candidate rule is guesswork, and a wrong rule here is worse than the
current gap because it would mislabel in both directions.

**Reverted.** `scripts/plan_migration_convergence.py` is byte-identical to its
committed state; the plan artifact is untouched; the approval hash is unaffected.

## The correct repair procedure

1. **Re-run the plan against the production-faithful replica, capturing
   `psql -v ON_ERROR_STOP=1` output per file** — one line per file naming its
   first abort and the statement that caused it. Step 4's replica recipe is
   reproducible from a read-only `pg_dump`; the recipe is in
   `CL12_STEP4_PRODUCTION_FAITHFUL_REPLICA_2026-10-23.md`.
2. **Derive the rule from those messages**, not from the file's keyword mix.
   Only once the actual causes are enumerated should a rule be written.
3. **Assert the rule against the seven known files as a negative control**, and
   against a sample of files that apply cleanly, before regenerating the plan.

This is the same discipline the project already applies elsewhere: establish the
failure by executing it, then build the guard from the observed failure — never
from a plausible mechanism.

## Consequence for the certification sequence

Unchanged and reinforced. The classifier repair stays on the pre-retry list, now
with the method attached instead of an assumed cause. Item 1 of that list —
making the aborting migrations replay-safe against the live state — is the
prerequisite for item 2: you cannot validate a classifier against files that have
not first been made to apply.

## Limitations

- The surviving hypothesis is **untested**. It is consistent with the observed
  GRANT/REVOKE/COMMENT composition of the six unexplained files, and with the
  step-3 finding that the closures are absent while 998's blanket grant is
  planned, but no abort message was read to confirm it.
- Two of the 25 aborts are known replica gaps (missing storage relations), so the
  true production-hazard set is at most 23.
