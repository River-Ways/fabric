# App Reliability & UI/UX Closure — Handoff (2026-10-26)

Workstream: Application Reliability & UI/UX (Developer 3).
Production freeze intact. No production writes, no migrations applied, no
deploys, no merges. All database access was read-only.

## 1. Starting point — BLOCKED

The brief says to start from the exact candidate SHA supplied by Developer 1.
**No candidate SHA was supplied in this conversation**, and the repository could
not be queried to discover one:

- `GITHUB_TOKEN` returns **401** on both `api.github.com/user` and
  `.../repos/akinsify00511-cpu/fabric` (token length 40 — expired, not revoked
  for cause). Confirmed with three separate attempts and both `Bearer` and
  `token` schemes.
- `git ls-remote origin` and `git fetch` prompt for a password and hang,
  confirming the remote credential is dead.

So the candidate branches named in the handoffs — `integrate/pre-ads-authz-closeout`,
`reconcile/final-candidate`, `fix/db-authz-closure-and-planner-columndrift` —
**could not be fetched or verified**.

Work below was performed against the branch already present and checked out:

| Item | Value |
| --- | --- |
| Branch | `fix/app-reliability-uiux-closure` |
| Base | `11ab8b5e` (PR #631 head `fix/ui-ux-staff-schema-contract`) |
| Base verified | PR #631 head is an ancestor of HEAD (`git merge-base --is-ancestor` → true) |
| Starting SHA | `590a57e` |
| Resulting SHA | `44ea275` |
| Pushed? | **NO** — push blocked by the dead token |

**Status: the required starting candidate was NOT obtained. Results below are
reproducible from `44ea275` on this branch, not from the integrated candidate.**

## 2. Defect ledger

### P0-1 — Profile save silently erased date of birth and emergency contact

| Field | Detail |
| --- | --- |
| Workflow | Profile → edit personal details → Save |
| Reproduced | Yes, before fixing |
| Root cause | `staff_hr_sensitive` does not exist live, so the read that populates these two fields errored and left both state values as `''`. `handleProfileSubmit` wrote `date_of_birth: null, emergency_contact: null` unconditionally. |
| Expected | A save preserves values the user did not change |
| Actual | Every profile save nulled both columns. Silent and irreversible. |
| Live evidence | `to_regprocedure('public.staff_hr_sensitive(uuid)')` → `NULL` |
| Fix | `src/pages/Profile.tsx` — treat an unavailable source as UNKNOWN, not empty: omit both columns unless actually read; disable the inputs with an explanation; state in the save message that the values were left unchanged |
| Regression test | `tests/frontend/pages/profileHrFields.runtime.test.tsx` (3) |
| Negative control | **Fires** — reverting the conditional fails "date_of_birth must not be written when unread" |
| Commit | `44ea275` |

### P1-1 — Security panel asserted a clean sign-in history it never read

| Field | Detail |
| --- | --- |
| Workflow | Settings → Security → Account Security panel |
| Reproduced | Yes, before fixing |
| Root cause | `my_security_events` does not exist live, so the fetch failed and returned `[]`. The panel rendered "No sign-in activity recorded yet". |
| Expected | Distinguish "no activity" (a real fact) from "could not check" |
| Actual | A security surface reported a reassuring negative it had not established |
| Live evidence | `to_regprocedure('public.my_security_events(integer)')` → `NULL` |
| Fix | `src/lib/securityEvents.ts` returns `{ events, ok }`; `SecuritySettings.tsx` renders an explicit unavailable state when `ok === false` |
| Regression test | `tests/frontend/lib/securityEventsAvailability.test.ts` (4) |
| Negative control | **Fires** — reverting `ok: false` to `ok: true` fails the availability test |
| Commit | `44ea275` |

### Already closed — verified, no change needed

`save_meeting_decision` overload ambiguity. Reproduced on a disposable
postgres:15 by creating both signatures, then calling with the frontend's exact
three named arguments:

```
ERROR: function public.save_meeting_decision(p_meeting_id => uuid,
       p_decision_text => unknown, p_rationale => unknown) is not unique
HINT: Could not choose a best candidate function.
```

After applying `zzzzzzzzzzzzzzzzzzzzzzzzz_rpc_overload_ambiguity_closure.sql`:
1 overload remains and the same call returns successfully. The closure is
correct and effective; live currently has only the 3-arg form, so today's
frontend call is already correct.

### Prior session (PR #632, commits `5e30706`)

People directory P0 (silent empty on a rejected staff read), Appraisals
(7 nonexistent columns on every save), Organogram reporting channels
(success reported while persisting nothing), Leads/Meetings/HR error surfacing.

## 3. Tests run

| Suite | Result |
| --- | --- |
| `tsc -b --noEmit` | PASS (0) |
| Full unit suite | **PASS 1404/1404** (155 files, +7 this session) |
| `vite build` | PASS (0 errors) |
| Schema drift gate | PASS (261 tables / 26 RPCs / 5 buckets backed) |
| Dead-UI gate | PASS |
| Design constitution gate | PASS (no drift growth) |
| Lint (changed files) | PASS — 0 errors, warning counts identical to baseline |

Environment separation, stated explicitly:
- **Local**: unit and runtime tests (jsdom, mocked PostgREST). This is what lets
  them simulate the drifted shapes.
- **Disposable database**: the `save_meeting_decision` reproduction and closure
  proof on postgres:15.
- **Live production**: read-only probes only (`to_regprocedure`, column
  privileges, overload enumeration, `has_function_privilege`).
- **Live end-to-end browser verification: NOT VERIFIED** — requires the
  migration chain applied, which is Developer 2's scope.

## 4. Not done / blockers

| Item | Status | Owner |
| --- | --- | --- |
| Candidate SHA from Developer 1 | **BLOCKED** — not supplied; remote unreachable | Developer 1 |
| GitHub access (fetch/push/CI) | **BLOCKED** — `GITHUB_TOKEN` 401 | Owner |
| Live end-to-end journey verification | **BLOCKED** — needs migrations applied | Developer 2 |
| CI evidence for this commit | **BLOCKED** — no runner (documented outage) | Owner |
| Remaining live drift (~16 columns, `comment_attachments`) | Developer 2's scope | Developer 2 |
| Broad journey audit (signup, invites, roles, CRM, finance, notifications, recovery) | **NOT VERIFIED** — could not be exercised without the candidate and a migrated database | Developer 3 (next session) |

## 5. Honest limits of this report

- The two fixes are verified against the **live schema** (proving the defect
  existed) and by **negative-controlled local tests** (proving the fix works).
  They are **not** verified end to end in a browser against the integrated
  candidate.
- No claim is made that any workflow "passed" because a component rendered.
- No production write, migration, deploy, merge, or billing change was made.
- Nothing in this workstream weakens RLS, tenant isolation, or authorization.

## 6. Tenant isolation evidence (read-only, live)

All three tables touched by this workstream enforce the tenant boundary in RLS
itself, so the frontend changes cannot widen access:

| Table | RLS | Policies | Tenant derivation |
| --- | --- | --- | --- |
| `performance_reviews` | enabled | 2 | `staff_id -> staff.business_id = get_current_staff().business_id` (USING **and** WITH CHECK) |
| `reporting_channels` | enabled | 1 | `business_id` joined to `staff.user_id = auth.uid()` (USING **and** WITH CHECK) |
| `staff_contracts` | enabled | 2 | `staff_id -> staff.business_id = get_current_staff().business_id` |
| `staff_functional_roles` | enabled | 4 | `staff_id` |
| `user_mfa` | enabled | 2 | `user_id` — `anon` has **no** SELECT |

Notes:
- `performance_reviews` and `reporting_channels` carry a WITH CHECK as well as a
  USING clause, so a cross-tenant write is rejected at the database, not merely
  hidden from reads.
- `security_audit_log` does **not** exist in the live database. The Account
  Security panel's primary source (`my_security_events`) is also absent — which
  is precisely why the panel was asserting an unverified negative (P1-1).
- No policy was created, altered, or dropped by this workstream. No GRANT or
  REVOKE was executed.
