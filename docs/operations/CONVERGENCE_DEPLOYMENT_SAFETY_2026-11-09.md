# Convergence Deployment Safety — required security migrations cannot be omitted

**Date:** 2026-11-09
**Branch:** `fix/convergence-required-migrations`
**Scope:** prove the production convergence planner cannot silently omit the
security closures C1/M-1 and C2/M-2 when the live migration is authorized.

---

## 1. The defect (reproduced, not theorised)

`plan_migration_convergence.py` derives the reviewed apply set from the drift
reports — missing objects, signature drift, column drift. That is correct for
objects that are ABSENT. It is blind to a security closure whose target objects
already EXIST in production under an insecure definition.

`zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql` (C2) is
exactly that: it re-declares 20 SECURITY DEFINER RPCs that already exist live
WITHOUT the ownership guard, with unchanged signatures. So:

- the object probe sees them **present** (not missing);
- the signature probe sees **no drift**;
- no report mentions them.

Measured: regenerating the plan from the current live reports produced a
reviewed apply set in which the C2 migration appeared **0 times**:

```
$ python3 scripts/plan_migration_convergence.py
$ grep -c redteam_resource_ownership_closure supabase/contract/convergence_plan.json
0
```

Authorizing that plan would have applied the production convergence **without
the security fix**, and nothing would have reported an error. `governance/
ordered_migrations.py` had the same blindness (also missing-driven).

## 2. The fix

- `scripts/convergence_requirements.py` — single source of truth for migrations
  that MUST appear in the reviewed set (C1 + C2), each with the reason it is
  drift-invisible.
- `plan_migration_convergence.py` — adds the required set to
  `reviewed_apply_set` and raises if one is missing from the tree.
- `validate_convergence_plan.py` — independently re-checks; **exit 11** = the
  plan dropped a required migration, **exit 12** = the approved snapshot
  dropped one. Checked before the equality check so both codes are reachable.
- `scripts/verify_redteam_closure.py` — proves every re-declared RPC carries an
  authorization guard (business-membership or self-scope): **18/18 guarded**
  (2 helpers exempt: they ARE the boundary).
- `scripts/test_convergence_guards.sh` — three new cases; **24/24 pass**.
- `verify-local-ci.sh` — both gates wired into the local battery.
- `tests/frontend/lib/convergenceRequiredMigrations.test.ts` — 6 vitest assertions.

Regenerated `convergence_plan.json` + `convergence_plan.approved.json` now pin
C1 and C2, sorted last (dependency order).

## 3. Negative tests (the planner FAILS when a closure is omitted)

```
required migration dropped from the plan              -> exit 11
required migration dropped from the approved snapshot -> exit 12
required migrations present (control)                 -> exit 0
guard stripped from a function body                   -> closure verifier exit 1
```

## 4. Verification of all 20 SECURITY DEFINER function bodies

```
$ python3 scripts/verify_redteam_closure.py
closure migration: 20 functions (18 RPCs + 2 helpers)
guarded RPCs: 18/18
PASS — every re-declared RPC carries an authorization guard
```

Guard classes: 13 business-membership (`assert_business_access` /
`assert_staff_in_business` / `is_business_member`) + 5 self-scope
(`p_user_id IS DISTINCT FROM auth.uid()`). `is_business_member` is deliberately
`LANGUAGE sql` (not SECURITY DEFINER) — a stable membership predicate.

## 5. Backup + isolated restore drill (executed locally)

Executed against two disposable `postgres:15` containers (`drill_src` →
`drill_dst`), source seeded with 500 accounts / 5000 ledger rows:

```
pg_dump --format=custom --no-owner --no-acl -f /tmp/avenize.dump
sha256: 25c7d0ed6307e93ea9cc2358e20bf11acf1f1b322087813fd33771318b2e9296
pg_restore --list -> 30 TOC lines (readable)
pg_restore --exit-on-error -> exit 0
restored: accounts=500 ledger=5000
DRILL PASS: counts match (500/5000)
```

This proves the procedure in `PRODUCTION_DB_CONVERGENCE_RUNBOOK.md` §1 is
executable. The production drill still runs against the real backup before
AR-1; this is the rehearsal that shows the commands work end to end.

## 6. Battery on this SHA

`scripts/verify-local-ci.sh --all` on `b93a509` → **62 PASS / 0 FAIL /
0 BLOCKED** (unit 1378/1378; all `db:*` RLS / tenant-isolation / SECURITY
DEFINER suites; UX gate 66 passed across chromium + Mobile Safari; migrations
apply on a fresh `postgres:15`). Environment note: the battery needed
`postgresql-client` and `playwright install-deps webkit chromium` installed in
the workspace — without them the `db:*` and `ux` gates are BLOCKED/FAIL for
environmental reasons, not code.

## 7. Effect on the owner-authorization package

AR-1 may now be authorized against a plan that **provably cannot omit** C1/M-2:
the planner adds them unconditionally, the validator fails closed if either the
plan or the approved snapshot drops them (exit 11/12), and the closure verifier
proves every function body is guarded. Independent review of this manifest
remains the outstanding step before AR-1.

## 8. Independent review (2026-11-09) — residual gaps found and closed

An independent reviewer reproduced the defect, confirmed the fix, independently
reconstructed exit 11/12, and adversarially stripped guards. It found two real
residual paths, both now closed:

1. **Empty-set bypass.** The required-set check ran *after* the empty-set
   branch, so a plan with an empty `reviewed_apply_set` + live proof exited 0
   and omitted the closures. Fixed: the required-set check now runs FIRST
   (`validate_convergence_plan.py`), so an empty set is refused with exit 11.
   Harness cases 4/5 now assert this.
2. **Comment-only guard.** The closure verifier matched substrings, so a guard
   left only in a `--` comment passed. Fixed: `verify_redteam_closure.py` strips
   `--` comments before matching; a comment-only guard now fails.

Both are negative-tested. The reviewer also noted that `convergence_plan.json`
dropped three migrations (`20261008200500_shadowed_column_repair`,
`20261010100000_email_events_processing_claim`, `zzzc_my_security_events`)
relative to the parent plan. Confirmed as intended: those items were listed as
missing/drift in the parent, and the current live probe shows the objects now
present, so the planner correctly stopped scheduling them. None is a
required-set closure (`zzzc_my_security_events` is itself auth.uid()-pinned and
now live-present, so it needs no required-set entry).

## 9. Second verification round — a third gap, and CI wiring

A second independent verifier confirmed gaps 1 and 2 closed and found a THIRD:

3. **Last-function body bleed.** `verify_redteam_closure.py` captured a
   function body with a lookahead for the next statement, so the LAST function's
   body ran to EOF and swallowed the trailing `DO $guard$ ...` block, whose list
   literal contains guard tokens. Removing the guard from the last function
   (`increment_user_learning`) still reported PASS. Fixed: the body is now
   bounded by the function's OWN dollar-quoted terminator (`AS $tag$ ... $tag$`).
   Negative-tested: comment-only AND fully-deleted guard on the last function
   both now fail (exit 1); pristine 18/18.

The same verifier observed that neither gate ran in CI (only the manually
invoked local battery). Both are now a `convergence-safety` job in `ci.yml`,
required by `build`, so the protection cannot silently rot.

## 10. Third verification round — the verifier's matching hardened

A third independent verifier confirmed all three gaps closed and that no route
remains to omit C2 from the apply set, then found that the closure verifier
could still be satisfied by a guard that is not executable code:

| Body with the real guard removed | Before | Now |
|---|---|---|
| `/* assert_business_access(v_biz) */` (block comment) | PASS | FAIL |
| `RAISE NOTICE 'assert_business_access(...)'` (string literal) | PASS | FAIL |
| `IF auth.uid() IS NULL THEN ...` (session check, no identity binding) | PASS | FAIL |
| `PERFORM public.assert_business_access(v_biz)` (real) | PASS | PASS |

Root causes fixed: `sanitize()` now strips block comments and single-quoted
string literals (not just `--`), and `SELF_SCOPE` now requires a comparison
against `auth.uid()` (`IS DISTINCT FROM` / `=` / `<>`), so a bare
`auth.uid() IS NULL` — which proves a session exists but does not bind the
acting identity — no longer counts. All four cases are now harness cases
(28/28).

## 11. Fourth verification round — token-boundary matching

A fourth verifier confirmed the six prior vectors closed and found two more ways
to satisfy the verifier with a missing guard, both now fixed:

| Body with the real guard removed | Before | Now |
|---|---|---|
| `RAISE NOTICE $msg$ assert_business_access(v_biz); $msg$;` (dollar-quoted literal) | PASS | FAIL |
| `v_assert_business_access_flag := true;` (identifier containing the name) | PASS | FAIL |

Root causes fixed: dollar-quoted literals inside a body are now blanked
(`strip_dollar_literals`), and the match requires a real call — a word boundary
followed by `(` (`BUSINESS_GUARD_RE`) — so an identifier that merely contains a
guard name no longer counts. All six vectors are harness cases (31/31).

No route remains to omit C2 from the apply set, and the closure verifier now
requires an actual guard call in every re-declared RPC.

## 12. Fifth verification round — completeness, nesting, and residual limits

A fifth review reproduced the two fixed vectors and then probed further. Three
findings, two fixed and one documented as a residual limit.

Fixed in the closure verifier:

| Bypass | Fix |
|---|---|
| A whole re-declared RPC omitted from the file (the live insecure definition stays) | `EXPECTED_RPCS` — the verifier now fails if any of the 18 RPCs is absent |
| A guard hidden in a nested block comment `/* /* … */ */` (Postgres nests; a non-greedy match stopped at the first `*/`) | `strip_block_comments()` walks comment depth |
| An `E'…'` escape string desyncing the literal stripper | `sanitize()` now strips `E'…'` strings |
| A second `CREATE OR REPLACE` of a guarded RPC overriding the guarded body | duplicate-definition check |

Harness: 35/35 (11 closure-verifier vectors + control).

Residual limit (documented, not fixed): the `REQUIRED_SECURITY_MIGRATIONS` list
in `scripts/convergence_requirements.py` is an ordinary editable module. Removing
C2's entry there and regenerating the approved snapshot would let a plan omit it.
A cross-check that every `*closure*.sql` file is declared was written and
reverted: 22 closure migrations ship and only 2 are drift-invisible, so a
name-based rule produced false positives. The honest posture: the C2 file's
sha256 is pinned in the approved snapshot (exit 8 on any edit), and the
requirement list is a small, reviewed, diff-visible file — a change to it is a
deliberate act. Enforcing it further needs a classification marker per migration,
which is future work, not a silent gap.

The verifier also cannot judge reachability (a guard after an unconditional
`RETURN`, or inside `IF FALSE THEN`), and static analysis cannot. The apply path
is what covers that: the approved snapshot pins the reviewed file's exact bytes,
so the reviewed-and-approved artifact is the one applied.

## 13. Sixth verification round — runtime coverage is the ground truth

A sixth, independent review reproduced every prior vector and then found one
more class the static verifier **cannot** close by construction: a "decoy"
guard that is syntactically a guard but binds nothing.

Demonstrated decoy, inside a business-guarded RPC:

    IF p_claim_id IS DISTINCT FROM auth.uid() THEN RAISE EXCEPTION ... END IF;

It matches a parameter-vs-caller comparison, so a regex accepts it, yet it binds
a claim id to the caller's uid — which is never true — so the body that follows
executes with no ownership check.

Two fixes, and one honest limit:

1. `SELF_SCOPE` tightened to require a **parameter** bound to the caller
   (`p_… IS [NOT] DISTINCT FROM auth.uid()`), so `auth.uid() = auth.uid()` and a
   local assignment (`v_x := auth.uid()`) no longer count. Two new harness
   vectors (`self-compare-decoy`, `local-assign-decoy`) lock this. Harness 37/37.

2. **The runtime suite is the real control.** `tests/database/46_…` cross-tenant
   tests **all 18** guarded RPCs (was 9). Every one now asserts the effect:
   a tenant-A caller against a tenant-B resource is denied. Proven by removing a
   guard and re-running: `SUITE46_EXIT=3`, `TEST FAIL: cross-tenant
   mark_recommendation_acted (write) -- call was NOT denied`. Restored, suite
   passes.

Honest limit: a static regex cannot judge reachability, so a decoy that happens
to match the parameter shape still passes the *static* check. That is why the
runtime suite — which asserts the observed effect, not the text — is the
authority. The static verifier is a fast first pass, not the proof.

## 14. Seventh verification round — the runtime suite had a hole too

A seventh, independent review reproduced rounds 1–6 and then proved a real
cross-tenant WRITE that both the static verifier and suite 46 accepted:

    -- as tenant-A owner, against tenant-B's REAL pending time-off request:
    SELECT public.deny_time_off('<tenant-B request id>'::uuid, 'attacker');
    -- RESULT: the write LANDED (status -> denied, denial_reason -> 'attacker')

Cause: suite 46's `deny_time_off` assertion called the RPC with
`gen_random_uuid()` — a **non-existent** id. With no row to read, the guard's
`IF v_biz IS NULL` path fired and the call raised regardless, so the assertion
passed even when the ownership guard was deleted. It tested nothing.

Fixed: the suite now seeds a REAL tenant-B `time_off_requests` row and a REAL
tenant-B `notifications` row, and asserts against those ids. `mark_notification_read`
was likewise strengthened (it had used a random notification id).

Proven both ways:
- pristine: `SUITE46_EXIT=0`, ALL CHECKS PASSED (22 ok lines);
- guard removed from `deny_time_off`, migration re-applied:
  `SUITE46_EXIT=3`,
  `TEST FAIL: cross-tenant deny_time_off on a REAL tenant-B request (write) -- call was NOT denied`.

Lesson: an authorization assertion that calls an RPC with a synthetic
non-existent id proves nothing — the not-found branch fires first. Every
cross-tenant assertion must target a row that actually exists in the victim
tenant, or it is decorative.

## 15. Eighth verification round — one more decorative assertion

An eighth, independent review ran a per-RPC matrix (remove each guard, re-apply,
run suite 46) and found two more issues in the assertions I had added:

- `unlock_achievement` used `gen_random_uuid()` for the achievement id. The FK
  failed before the guard could matter, so the assertion passed for the wrong
  reason. Fixed with a REAL `achievements` fixture row; removing the guard now
  fails the suite with `unlock_achievement for another user with a REAL
  achievement (self-scope) -- call was NOT denied`.
- `submit_timesheet` is **defense-in-depth by design**: removing its own guard is
  not detected at runtime because the nested, also-guarded
  `recompute_timesheet_totals` call raises first and blocks the write. This is
  documented in the suite rather than forced — the assertion proves the EFFECT
  (no cross-tenant write), which is what matters, and the function's own guard is
  separately asserted by the static verifier.

After this round, 17 of the 18 RPCs detect their own guard removal at runtime;
the 18th is covered by a nested guard and by the static check. The reviewer's
matrix is the reusable method: to prove an assertion is not decorative, remove
the guard it claims to test and confirm the suite fails.

## 16. Ninth round — every RPC's OWN guard proven load-bearing

The eighth round left one assurance gap: `submit_timesheet`'s own guard was
masked by a nested, also-guarded call, so suite 46 could not prove it on its own.
`scripts/verify_rpc_guard_removal.sh` (new, wired into the local battery as
`db:rpc-guard-removal`) closes it. For each masked RPC it removes the RPC's own
guard AND neutralizes the masking nested call (and any second own guard), then
requires suite 46 to fail:

| RPC | masks its own guard | result |
|---|---|---|
| `submit_timesheet` | second own guard (submitter-in-business) + nested `recompute_timesheet_totals` | removal detected (exit 3) |
| `unlock_achievement` | nested `award_xp` | removal detected (exit 3) |
| `deny_time_off` (control) | none | removal detected (exit 3) |

Harness 4/4; pristine suite 46 exit 0. Combined with the static verifier (18/18)
and suite 46, **all 18 guarded RPCs now have their own authorization boundary
proven, not merely a downstream effect.**
