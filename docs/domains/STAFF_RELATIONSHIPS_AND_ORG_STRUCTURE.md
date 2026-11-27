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
| `departments` | on | 5 | 4 refs | Live; duplicate-column guards in place |
| `teams` | on | 2 | 2 refs | Live; lead and department |
| `staff_assignments` | on | membership + admin policies | Organization, Departments | Canonical department/team/position assignments; tenant-scoped membership read |
| `reporting_structure` | on | — | **0 refs** | Orphaned: no client reader |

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
- Team membership reuses `staff_assignments(team_id, staff_id)` as the canonical
  join model; no parallel `team_members` table is introduced. The
  `staff_assignments_business_read` policy exposes only same-business
  assignments, and `enforce_staff_assignment_tenant` rejects cross-business
  staff/team/department/position links. The Organization surface now supports
  owner/admin add/remove and displays team members. CI-backed database and
  frontend regression tests are pending before this item is certified closed.

## Permissions and the sensitive-field exposure

`staff_member_read` (SELECT) allows any member of the business to read **every
row** of every colleague in that business:

```
business_id IN (SELECT business_id FROM get_current_staff()) OR user_id = auth.uid()
```

That row policy is intentional for a directory. The defect was that `authenticated`
also held **column-level SELECT on every staff column**, so `date_of_birth` and
`emergency_contact` were readable by any colleague — personal data the profile UI
itself labels "Visible to authorized HR/admin users". RLS is row-level only, so
the fix is column-level (COL-03, now closed).

Closed in `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql`: the
table-wide SELECT is replaced with a per-column grant covering every column
except `date_of_birth` and `emergency_contact`. Two SECURITY DEFINER RPCs carry
the legitimate use cases:

* `staff_visible_birthdays()` — month/day only, tenant-scoped, for the Company Wall.
  It never returns a year, so it cannot leak an age or a full date of birth.
* `staff_hr_sensitive(staff_id)` — full values for the member themselves and for
  owner/admin, matching the profile UI's promise.

`phone` and `email` deliberately remain readable: they are approved professional
directory information ("find and contact colleagues"). Compensation is **not** on
`staff`; it lives in `payroll_*`, `staff_contracts`, `positions`,
`performance_reviews` and `resources`, each with its own RLS. That separation is
correct and should be preserved.

## Known gaps

See the ledger. Highest-priority open items: colleague discovery has no
server-side searchable projection (COL-01); no team-membership model (COL-04);
`reporting_structure` is orphaned so reporting lines cannot be surfaced (COL-02);
duplicate department columns (COL-05).
