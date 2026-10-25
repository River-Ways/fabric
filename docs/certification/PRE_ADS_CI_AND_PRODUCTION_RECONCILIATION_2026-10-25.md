# Pre-ads: CI outage diagnosis and production-change reconciliation (2026-10-25)

**Status:** NO-GO unchanged. This document records two findings that change the
recovery plan. Neither authorizes any production change.

## 1. CI failure is account-level, not runner-type and not the branch filter

The working hypothesis was that a Windows self-hosted runner was needed, or that
the branch filter excluded the certification branch. Both were tested directly.

**The hosted fallback fails too.** `Avenize Free CI Proof`
(`.github/workflows/free-ci-proof.yml`) targets `runs-on: ubuntu-24.04`, a
GitHub-hosted runner. Dispatched against the certification branch, its single job
returned:

```
conclusion = failure
runner_id  = 0
runner_name = ''
labels     = ['ubuntu-24.04']
started    = 16:59:05Z   completed = 16:59:07Z   steps = 0
```

Two seconds, no runner assigned, no step executed. A GitHub-hosted job cannot be
blocked by a missing self-hosted runner, so the cause is not the runner label.

**Canonical CI fails the same way.** A `workflow_dispatch` of `ci.yml` against the
branch produced 18 jobs, all `conclusion=failure`, all `steps=0`,
`runner_id=0`. So it is not the branch filter either — manual dispatch bypasses
`on.push`/`on.pull_request` entirely.

**Repo-wide.** Of the 40 most recent workflow runs across every workflow,
**zero succeeded**. The last success anywhere was 2026-10-20T10:06Z.

**Signature.** `runner_id=0`, empty `runner_name`, `runner_group_id=0`, all
`steps=[]`, failure within ~2–10 s. This is what GitHub reports when it declines
to allocate a runner — the classic shape of an exhausted included-minutes
allowance or a spending limit, or Actions disabled for the repository. It is not
a code failure and not a missing-runner failure.

**Consequence:** registering a self-hosted runner will not by itself fix the
canonical workflow, and neither will widening the branch filter. Both are
necessary but not sufficient. The account-level cause must be cleared first.

**Diagnosis step for the owner:** Settings → Billing → Actions (included minutes
remaining, spending limit), and Settings → Actions → General (is Actions enabled
and permitted for this repository).

## 2. The free self-hosted runner is also offline

`Avenize Free Self-Hosted Certification`
(`.github/workflows/free-self-hosted-certification.yml`) is the documented
zero-cost runner, targeting `[self-hosted, Windows, X64, avenize-free]`. Its most
recent run has been `queued` since 2026-10-25T14:58Z with no runner picking it
up, and the two runs before it were cancelled. So even if the account-level
allocation is restored, this workflow still needs the owner's Windows machine
online.

## 3. Branch filters were genuinely wrong, and are now fixed

Independent of the outage: `ci.yml` triggered `on.push` only for
`main`, `develop` and `fix/continuous-operationalization-*`, and `on.pull_request`
only for `main`. The certification branches and the
`reconcile/pre-ads-final-certification` base were excluded, so those pushes and
PRs would receive no checks even on healthy runners. Both filters are widened in
this change to cover `fix/pre-ads-*`, `integrate/pre-ads-*` and
`reconcile/pre-ads-*`, and the PR base branch.

## 4. A production change WAS applied on 2026-10-25 — reconciled, no conflict

The owner asked whether "nothing applied" was intended to mean no production
changes at all. It was not: a separate workstream applied a change.

Commit `a90a5bc9` ("APPLY the isolated P0 export-enumeration closure to
production", on PR #628) states it was applied to production 2026-10-25T16:45Z:
`zzzzzzzzzzzzzzzzzzzzz_export_table_enumeration_p0_closure.sql`, four statements
in one transaction, on the object `public.list_exportable_business_tables()`.
The message records a 12/12 in-transaction verification and an independent
read-only post-change check.

**Scope:** that migration is *not* in this package's 39-migration apply set, and
it is not in this branch's tree. It closes a live metadata-disclosure defect: the
live function was `SECURITY DEFINER` with no role check, so any authenticated
member — including plain `staff` — could enumerate all 363 business-id-bearing
table names, including payroll and financial tables.

**Reconciled against this package — no conflict, three independent checks:**

1. **Identical body.** The P0's `list_exportable_business_tables()` definition and
   this package's closure
   (`zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql`) are **byte-identical**:
   902 characters, compared directly. Both include the
   `get_current_staff()` owner/admin guard.
2. **Identical grant model.** Both `REVOKE ... FROM PUBLIC` and `GRANT EXECUTE ...
   TO authenticated`, keeping `anon` revoked. The P0 explicitly explains why
   `authenticated` must keep EXECUTE — the export Edge Function calls this RPC
   with the caller's JWT, so revoking would break the legitimate export flow.
   This package's closure does the same thing for the same reason.
3. **Inventory unchanged.** The P0 records 655 public functions before and after,
   because `CREATE OR REPLACE` adds none. This package's 2026-10-23 read-only
   probe recorded 655 functions and 537 tables — the same counts. So the
   production change did not move the numbers this package's plan was built from.

**Why this matters and is not merely tidy:** this package's closure contains the
*same* `CREATE OR REPLACE` for the *same* function with the *same* body. Applying
it is therefore idempotent with respect to the P0 — it re-asserts the identical
definition rather than reverting the fix. Had the bodies differed, applying this
package would have silently reverted a P0 that was applied out of band, and the
rehearsal would not have caught it, because the defect exists only in production.

**One honesty caveat:** the identical body proves the two agree; it does not prove
the live ACL is exactly `{postgres=X, authenticated=X}`. The P0's own post-change
check reports it, and this package's rehearsal does not observe live grants. If
the ACL has drifted, this package's `REVOKE ... FROM PUBLIC` + `GRANT ... TO
authenticated` would normalise it toward the reviewed model, which is the
intended direction, but that should be confirmed at deployment time.

## 5. What remains

- **Account-level Actions cause** — owner action, section 1.
- **Free self-hosted runner online** — owner action, section 2.
- **Production approval** — unchanged; package and plan hash
  `2549586d4ee866a80aa25956840fd4c837018ca00ef784b05576d46e34866602` are
  untouched by this document.
- **Real payment** — last, after the above.
