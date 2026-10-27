# Developer 3 — Integration Enabler (2026-10-26)

Purpose: give Developer 1 the two highest-value reliability fixes in a form that
does not depend on PR #631 or on my branch, so they can be applied to whichever
candidate is established. This is a patch, not a status report.

## Why this exists

The decision asked for "an authoritative candidate SHA with Developer 3's fixes
integrated". GitHub access is still unavailable (`GITHUB_TOKEN` -> 401 on both
`/user` and the repo endpoint), so I cannot push or open a PR. What I can do is
prove the fixes are candidate-independent and hand over a tested patch.

## Overlap analysis (measured)

| Set | Files |
| --- | --- |
| PR #631 changed vs main | 13 files, including `Appraisals.tsx`, `HumanResources.tsx`, `Leads.tsx`, `Organogram.tsx`, `staffColumns.ts` |
| My work changed | 17 files |
| **Intersection** | `Appraisals.tsx`, `HumanResources.tsx`, `Leads.tsx`, `Organogram.tsx` |

So 4 files genuinely overlap with PR #631. But the two highest-value fixes touch
files PR #631 never touched:

- `src/pages/Profile.tsx`
- `src/lib/securityEvents.ts`
- `src/pages/SecuritySettings.tsx`

Also measured: `src/lib/staffColumns.ts` **already exists on main**, so PR #631's
staff-directory projection work is already integrated upstream. My People.tsx
change is additive error-surfacing on top of it.

## Standalone patch — verified, not assumed

Patch: `docs/operations/patches/standalone-profile-hr-and-security-panel.patch`

Applies to `main` (19ab766) with `git apply --check` -> **exit 0**, then applied
for real and verified in a throwaway worktree:

| Check on main + patch | Result |
| --- | --- |
| `git apply --check` | PASS (exit 0) |
| `tsc -b --noEmit` | PASS (0) |
| `profileHrFields.runtime.test.tsx` + `securityEventsAvailability.test.ts` | **PASS 7/7** |

This is the point: the two fixes are **candidate-independent**. They do not
require PR #631, my branch, or any other developer's work. Developer 1 can apply
this patch to the authoritative candidate and re-run the two test files.

## What is in the patch

1. **P0 — Profile save must not erase unreadable HR fields.**
   `staff_hr_sensitive` is absent live (`to_regprocedure` -> NULL), so the read
   errored, both fields stayed `''`, and every save wrote `null` over stored
   date of birth and emergency contact. The patch treats an unavailable source as
   UNKNOWN: omit the columns unless actually read, disable the inputs with an
   explanation, and say so in the save message.

2. **P1 — Security panel must not assert an unverified negative.**
   `my_security_events` is absent live, so the fetch failed and returned `[]`,
   and the panel rendered "No sign-in activity recorded yet". The patch returns
   `{ events, ok }` and renders an explicit unavailable state when `ok` is false.

Both are negative-controlled: reverting either makes its test fail.

## What Developer 1 still needs to do

1. Apply the patch (or cherry-pick `44ea275`) onto the authoritative candidate.
2. Re-run the two test files there, plus `tsc`.
3. Record the resulting SHA.
4. Decide on the 4 overlapping files (`Appraisals`, `HumanResources`, `Leads`,
   `Organogram`) — these are the PR #631 collision surface and are a merge
   decision, not something I can resolve without the candidate.
5. The earlier session's commits (`5e30706`) cover those files; they are on my
   branch and need the same treatment.

## Unchanged position

- Ads Gate: **NO-GO**. Production freeze in effect.
- Milestone reached: **1 (code complete)** for the two fixes, and now also
  proven candidate-independent. Milestones 2 and 3 are untouched.
- No production write, migration, deploy, merge, or billing change was made.
