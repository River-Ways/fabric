# DOMAIN: STAFF RELATIONSHIPS AND ORG STRUCTURE

**Status:** Source-evidence inventory. No live production claim.
**Scope:** how the organization is modelled, how reporting and ownership are
expressed, and what a colleague can discover about another colleague.
Consolidates with `ORGANIZATION.md` (structure CRUD, subsidiaries, governance)
and `PERMISSIONS.md` (the authorization layers); it does not restate them.

## Purpose

Let an authorized person answer: who owns this, who do I report to, who do I
escalate to, and who is the right colleague for this need — without exposing
private HR records.

## Entities (verified against the live schema)

| Table | RLS | Policies | Client use | Assessment |
|---|---|---|---|---|
| `staff` | on | 3 | 65 refs | Canonical person + membership |
| `departments` | on | 5 | 4 refs | Live; **duplicate column pairs** (see below) |
| `teams` | on | 2 | 2 refs | Live |
| `reporting_structure` | on | — | **0 refs** | Orphaned: no client reader |
| `team_members` | — | — | — | **Does not exist** |

### Role vocabulary (DB-enforced)

`staff.role` and `staff.active_role` both allow
`owner | admin | manager | team_lead | staff`. `staff.member_kind` is identity,
not a grant: `owner | staff | consultant | vendor | expert | partner`.

There is **no `reports_to` / `manager_id` column on `staff`**. Reporting lines
are only expressible through `reporting_structure (staff_id, manager_id)` — which
has no client reader. A user's `role` therefore does **not** prove a reporting
relationship; manager authority must be modelled explicitly, not inferred.

### Structural defects

- `departments` carries **duplicate column pairs**: `parent_department_id` and
  `parent_id`; `head_staff_id` and `head_id`; plus a redundant `manager_id`
  alongside `head_staff_id`. Currently consistent (0 divergent rows), but two
  writers could silently diverge them. Canonical pair needs to be chosen and the
  duplicates retired.
- `teams` has `lead_id` and `department_id` but no membership join table, so
  "who is on this team" is **not modellable**.

## Permissions and the sensitive-field exposure

`staff_member_read` (SELECT) allows any member of the business to read **every
column** of every colleague row in that business:

```
business_id IN (SELECT business_id FROM get_current_staff()) OR user_id = auth.uid()
```

`authenticated` holds column-level SELECT on all staff columns, including
`date_of_birth`, `emergency_contact`, `phone`, and `email`. RLS is
row-level only, so the directory is **column-exposed**: `People.tsx` selects `*`,
and `CompanyWall.tsx` reads `date_of_birth` for every colleague to build a
birthday wall. This is a real confidentiality question for a staff-facing
directory and is tracked as COL-03 in the ledger.

Compensation is **not** on `staff`; it lives in `payroll_*`, `staff_contracts`,
`positions`, `performance_reviews` and `resources`, each with its own RLS. That
separation is correct and should be preserved.

## Known gaps

See the ledger. Highest-priority open items: colleague discovery has no
server-side projection separating directory fields from private fields; no
team-membership model; `reporting_structure` is orphaned so reporting lines
cannot be surfaced; duplicate department columns.
