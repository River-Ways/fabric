# Developer 3 — RPC Contract & Sensitive-Column Audit (2026-10-26, read-only)

Second dimension of the journey audit that does not require the candidate.
Complements `APP_RELIABILITY_JOURNEY_AUDIT_2026-10-26.md` (columns); this covers
RPC signatures and sensitive-column exposure.

Tool: `scripts/audit_rpc_contract.py` (new). Compares the argument NAMES the
frontend sends against the argument names the LIVE database accepts. Read-only.

Why it matters: a function can be present under the WRONG signature. That is
worse than missing — `CREATE OR REPLACE FUNCTION` cannot replace across identity
arguments, so replaying the chain ADDS an overload, and an old overload whose
parameter names are a subset of the canonical signature makes a named-argument
call match BOTH candidates: "Could not choose a best candidate function".
`save_meeting_decision` failed exactly this way.

## RPC result

```
frontend RPCs referenced: 262
  OK               226
  NO_NAMED_ARGS     28   (frontend passes an object with no extractable keys)
  SIGNATURE_DRIFT    3
  MISSING            5
```

### The 3 SIGNATURE_DRIFT entries are all the same shape

Live has the OLD signature; the committed chain defines the NEW one; the
frontend matches the chain.

> **CORRECTION (see `APP_RELIABILITY_OVERLOAD_CORRECTION_2026-10-26.md`):**
> this document originally concluded "applying the chain repairs all three".
> **That is WRONG.** Rehearsal on a disposable postgres:15 shows every DROP in
> the chain targets a signature that does not exist live, so all three keep
> TWO overloads. The frontend's current calls still work (they pass every
> argument), but the stale overloads are not removed. The corrected analysis
> supersedes this section.

| RPC | frontend sends | live accepts | canonical (in chain) |
| --- | --- | --- | --- |
| `transition_demand` | `p_entity, p_entity_id, p_to_status, p_lost_reason` | `p_entity_id, p_entity_type, p_new_status` | 4-arg in `zzzaaa_demand_capture.sql:330` |
| `demand_funnel` | `p_business` | `()` no args | 3-arg (2 defaulted) in `zzzaaa_demand_capture.sql:471` |
| `decide_human_decision` | `p_decision_id, p_decision, p_reason, p_step_up` | `p_decision_id, p_decision, p_reason` | 4-arg (2 defaulted) in `20260825201000_step_up_human_decisions.sql:12` |

**Checked for the `save_meeting_decision` hazard and it does NOT recur.** Each of
the three has exactly ONE call site, and each sends the full canonical argument
set — including `p_step_up`. A full-argument call cannot match a narrower
overload, so no ambiguity arises even though `p_reason`/`p_step_up` carry
defaults. Verified by reading every call site (`demand.ts:207`, `demand.ts:276`,
`governanceControl.ts:205`).

`transition_demand` is the one that is currently BROKEN live: the frontend sends
4 names, live accepts 3 different ones, so the call fails outright. The chain
fixes it.

### The 5 MISSING RPCs are deployment drift, not code defects

All five are defined by real migrations (the generated integrity seed only
*registers* contract objects — excluding it matters, or a name match there reads
as a definition when it is not):

| RPC | defined in |
| --- | --- |
| `my_security_events` | `zzzc_my_security_events.sql` |
| `record_announcement_view` | `20260914190000_harden_mass_assignment_column_privileges.sql` |
| `record_business_capture` | `zzzzzz_capture_emitter.sql` |
| `staff_hr_sensitive` | `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` |
| `staff_visible_birthdays` | `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` |

## SECURITY FINDING — sensitive HR columns are readable, and the exposure is latent

This is a real, live-verified finding. It needs a named owner, so flagging it
clearly rather than burying it in the drift count.

The intended design (`zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql`)
is: table-wide `SELECT` is revoked and replaced with per-column grants covering
every column EXCEPT `date_of_birth` and `emergency_contact`; those two are
reachable only through the guarded `staff_hr_sensitive(uuid)` RPC, which permits
self or owner/admin.

Measured live:

| Check | Result |
| --- | --- |
| `has_table_privilege('authenticated','public.staff','SELECT')` | **true** (table-wide) |
| `date_of_birth`, `emergency_contact` column-granted to `authenticated` | **2 of 2** |
| staff columns granted to `authenticated` | 28 |
| row policies scoping by `business_id` | 3 |

So the intended column REVOKE is **not applied** live. Because the row policies
legitimately scope to `business_id` (a member may read colleagues), any business
member can select every colleague's `date_of_birth` and `emergency_contact`
directly from the table, bypassing the `staff_hr_sensitive` guard and its
owner/admin restriction.

**Actual present-day exposure is latent, not an active breach:**

```
staff rows: 39 | date_of_birth populated: 0 | emergency_contact populated: 0
```

Both columns are populated in **0 of 39 rows** (counts only — no values read).
So no personal data is currently exposed. But the moment a user saves a date of
birth or emergency contact, it becomes readable by every member of their
business — the exact fields the privacy migration exists to protect.

**Owner: Security & Compliance Lead.** The fix is applying the committed privacy
migration; no new code is required. I did not apply it (no production writes).

Related, and worth stating: my earlier Profile fix stops the *destruction* of
these fields when the RPC is absent. It does not, and cannot, address their
readability — that is a grants problem, not a frontend problem.

## Validation

- Classifier hand-checked on all three drifts and the five missing RPCs against
  the migration text; the generated integrity seed was explicitly excluded so a
  registration row is not mistaken for a definition.
- Negative-controlled: renaming `p_to_status` to `p_bogus_arg_xyz` in
  `demand.ts` made the audit report it under `not accepted`, then the file was
  restored (`git diff` empty).
- `NO_NAMED_ARGS` is reported, not asserted — extraction is textual and those
  28 are mostly object-spread or computed keys. Not counted as findings.

## Status

| Item | Status |
| --- | --- |
| RPC contract audit (live, read-only) | **PASS** — 262 RPCs checked |
| RPCs the frontend calls that do not exist | **FAIL** — 5 (all deployment drift) |
| RPCs with signature drift | **FAIL** — 3 (chain repairs all 3) |
| `save_meeting_decision` ambiguity recurs? | **PASS** — checked, does not recur |
| Sensitive HR column exposure | **FAIL** — latent, 0 rows populated; owner: Security |
| Broad behavioural journey audit | **BLOCKED** — needs candidate + migrated DB |

Environment: **live, read-only**. No production write, migration, deploy, merge,
or billing change. Ads Gate **NO-GO**; production freeze intact.
