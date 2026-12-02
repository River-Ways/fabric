# P1 REVIEW LEDGER — 2026-12-02

**Scope:** the three highest-risk authorization and money PRs in the backlog, in
the owner's stated order: #723, #725, #724.
**Method:** read the migrations, edge functions and tests at each head SHA.
Verdicts are posted as review comments on the PRs themselves.
**Baseline:** `main` @ `ee85366`.

---

## #723 — multi-business workspace and authorization — **NOT MERGED**

Head `d9332a87`, 88 files: 7 migrations, 9 edge functions, 6 new DB suites,
438-line `businessContext.test.tsx`.

**Right:** target-business-first resolution (resolve the resource's tenant, then
prove one active membership in *that* tenant) instead of inferring the tenant
from an arbitrary staff row. `count(*) <> 1` fails closed on duplicate actor
rows. `42501` on refusal rather than an empty result. The SQL predicate
`COALESCE(is_active,true) AND COALESCE(active,true)` matches the rule documented
in `20261008202000_staff_active_identity_repair.sql`.

**Finding 1 (should fix):** the class is not closed. Fourteen edge functions
resolve membership inline on `main`; this PR migrates nine. Of the six untouched,
`subscription-management` still does `.eq('user_id',…).eq('active',true).limit(1)`
and then reads, cancels and creates checkout against that arbitrary business —
the same defect, in the highest-consequence function. `campaign-send`,
`parse-intent` and `transcribe-meeting` have the same shape; `paystack-reconcile`
fails closed but is unusable for multi-business users; `portal-invitation-send`
is correctly scoped by `inv.business_id`.

**Finding 2 (should fix):** `_shared/security.ts` uses `.eq('is_active', true)`
while the SQL uses the COALESCE rule. A NULL `is_active` is a member to every
RPC and a non-member to every edge function — one predicate, two semantics.

---

## #725 — invoice authorization and Paystack settlement — **MERGE after one mechanical fix**

Head `288d82c3`, 15 files.

**Verified rather than trusted:**
- `settle_paystack_payment` is service_role-only by an in-body `RAISE` guard
  *and* a grant. The guard is the control that matters: a new function inherits
  Postgres's default `EXECUTE TO PUBLIC`, so a grant alone would not have
  restricted it.
- `create_invoice` / `record_invoice_payment` are revoked from `PUBLIC, anon`
  and granted to `authenticated`; the body enforces `owner, admin, manager` to
  create and `owner, admin` to approve, matching the declared capability
  contract.
- Legacy success rows are quarantined as `needs_reconciliation` rather than
  replayed, because "their side-effect completion is unknowable". Replaying
  them risks a duplicate financial credit; refusing to guess is the right call.
- 5 `FOR UPDATE` sites, a `settlement_state` check constraint, and idempotency
  throughout.

**Finding:** the `zzzz…` ordering that keeps these `REVOKE`s after the `998`
blanket grant is asserted in a comment and enforced by nothing. A future file
with a longer z-prefix would sort earlier and re-grant. The migration-apply
check should enforce "last in chain", not letter counting.

---

## #724 — payroll reconciliation — **HOLD on one factual question**

Head `27581441`, 8 files.

**Right:** the old code wrapped `DROP TABLE … CASCADE` in
`EXCEPTION WHEN OTHERS THEN NULL` and dropped unconditionally on the reasoning
that "no frontend consumer" meant "no data". That reasoning is unsound and the
replacement (abort when rows exist, archive verified rows) is correct.

**Problem:** it achieves this by rewriting a dated historical migration,
`20260818130000_reconcile_duplicate_tables.sql`. If that file has been applied
anywhere, the chain no longer reproduces the deployed schema — which undermines
the convergence work the change exists to protect.

The deciding question is factual and unanswerable from this environment:
**has `20260818130000` been applied to the live database?** No `SUPABASE_DB_URL`
here, and the contract manifest does not record application history. If unapplied,
the rewrite stands with a paragraph of evidence. If applied, the guard must move
to a new `zzzz…` closure migration and the historical file must stay byte-identical.

---

## What these reviews did not cover

- The 60+ page-level edits in #723 (`People`, `Payroll`, `Approvals`, `CRM`, …).
- `FinanceNigeria.tsx` line by line in #725.
- Rendered behaviour of any of the three.
- Whether #723's frontend changes agree with its own migrations — a separate
  contract check.

## Order for the next pass

The three above are now blocked on specific answers, not on more review:
#723 needs the remaining five edge functions migrated (or scoped out), #725 needs
the ordering convention enforced, #724 needs the application-history fact. Those
are cheap. The next PRs in the P1 queue are the tenant-RPC guard cluster.
