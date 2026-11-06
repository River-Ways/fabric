# AVZ-29 — Live-only policy inventory and classification

Status: **INVESTIGATION — read-only. No cleanup authorised, none proposed for execution.**
Condition 3 of the owner's five preconditions. Prepared against live
(`SUPABASE_DB_URL`, PostgreSQL 17.6) and the candidate chain applied to a clean
`postgres:15.19`.

Method: `pg_policies` for both catalogs, comparing
`(schema.table, policyname)` for identity and
`(table, cmd, roles, permissive, md5(qual), md5(with_check))` for predicate
equivalence. `md5` is used so the comparison is on the real predicate text, not a
name.

---

## 1. Headline classification

| Class | Count |
|---|---|
| **Exact match** (same table, same policy name) | 798 |
| Same table, **identical predicate**, different name | 3 |
| Same table, **different predicate** (or cmd/roles/permissive) | **420** |
| On a relation the candidate does not have | 74 |
| **live-only total** (by table+name) | **497** |
| candidate-only policies (for context) | 295 |

The earlier figure of 486 live-only policies counted by name alone. Comparing by
`(table, name)` gives **497**; the difference is name reuse across tables. The
number you should cite is **497**.

---

## 2. Permissive-shape scan (the security question)

The concern is not that live has extra policies. It is that a live-only policy
might grant broader access than the candidate intends. Every live-only
different-predicate policy was tested for the four shapes that would indicate a
loosened boundary:

| Shape tested | Found |
|---|---|
| `SELECT` with no `USING` qualifier (world-readable) | **0** |
| `UPDATE` / `DELETE` / `ALL` with no `USING` qualifier (unrestricted write) | **0** |
| `INSERT` with no `WITH CHECK` (unrestricted insert) | **0** |
| `USING` or `WITH CHECK` that is literally always-true (`true`, `1=1`) | **0** |
| No tenant or user predicate anywhere (`business_id`, `auth.uid()`, `get_current_staff`, `user_id`) | **0** |

**No live-only policy is permissive.** Each of the 420 carries a tenant or user
predicate on its operative side. Sampled predicates on the highest-risk tables
confirm the shape:

- `staff.staff_owner_manager_update` — `business_id = (select business_id from get_current_staff() where role = any(array['owner','manager','admin']))`
- `staff.staff_tenant_read` — `business_id = (select business_id from get_current_staff())`
- `bank_accounts.bank_accounts_tenant_read` — same tenant form
- `invoices.invoices_select_same_business` — same tenant form

Command distribution across the 420: `SELECT` 142, `INSERT` 80, `UPDATE` 69,
`ALL` 66, `DELETE` 63.

---

## 3. The three policies the candidate explicitly drops

Checked against the candidate's own `drop policy ... on ...` statements, matching
on `(table, name)` rather than name alone. Only **three** live-only policies are
explicitly dropped:

| Table | Live policy | Candidate replacement | Assessment |
|---|---|---|---|
| `handoffs` | `handoffs_managing` `[ALL]`, roles `public` | `handoffs_insert`, `handoffs_update`, `handoffs_delete`, `handoffs_select` | **Tighter.** Live's single `ALL` policy is split by command. Live's predicate is business-membership only, so any member could update or delete any handoff; the candidate's split is the closure recorded in the collaboration work. |
| `notifications` | `notifications_member_manage` `[ALL]` | `notifications_recipient_delete/insert/read/update` | **Tighter.** Same split-by-command shape, recipient-scoped rather than member-scoped. |
| `copilot_messages` | `copilot_messages_business_select` | `copilot_messages_recipient_select` | **Tighter.** Recipient-scoped instead of whole-business. |

An earlier pass reported six; that was a name-only match and included
`meeting_chat_messages` and `workflows`, whose policy sets are in fact identical
between the two catalogs. Corrected here.

**These three drops are improvements, not losses.** No live-only policy that
provides protection is removed by the candidate.

---

## 4. What remains genuinely unverified

Two classes still need per-policy review, and this document does not claim to
have completed it:

### 4a. The 420 same-table different-predicate policies

Established: none is permissive (section 2). Not established: whether each live
predicate is **equivalent to, tighter than, or looser than** the candidate's
predicate for the same table and command. Predicate-equivalence is a semantic
comparison; an md5 difference proves the text differs, not the direction.

The correct next step is a per-table side-by-side of live vs candidate
`qual`/`with_check` for these 420, classifying each as equivalent / live-tighter /
candidate-tighter. That is a bounded piece of work (158 tables) and is **not**
included here.

### 4b. The 74 policies on relations the candidate lacks

These sit on the 40 live-only relations (for example `company_profiles`,
`intelligence_signals`, `credit_notes`, `business_os_*`). They cannot be assessed
by comparison, because the candidate has no counterpart. Assessing them requires
reading each live relation's purpose and its policy together, which is a separate
investigation into what those live-only relations are for.

---

## 5. Direction of the risk

The inventory supports a narrower claim than "the policies are fine":

- **Live is not under-protected relative to the candidate** in any way found by
  this scan: no permissive shape, and the only three drops are tightenings.
- **The candidate is not a policy superset.** Applying it would leave 497
  live-only policies in place, 420 of them differing from the candidate's intent
  for the same table. Whether that matters depends on section 4, which is open.
- **A narrow Option A repair does not touch any of this.** It changes no policy.
  So Option A leaves the 497 in place by design, and that is acceptable only
  because none is permissive and none is load-bearing for the two function
  repairs.

---

## 6. Recommendation

Do not authorise policy cleanup. The evidence does not support deletion, and the
naming difference is not by itself evidence of anything.

Recommended sequence:

1. Complete section 4a (the 420) as a read-only classification. It is bounded.
2. Complete section 4b (the 74) by first identifying what the 40 live-only
   relations are for.
3. Only then decide whether any live-only policy should be reconciled, and
   whether that belongs in the Option A package or a later one.

Until then, the 420 and the 74 remain **explicitly unverified**, as you directed.
