# Stage 2 — independent verification brief

For the independent reviewer (Session 5). This brief exists so verification does not
depend on the author's narration. Every item names the exact command, the expected
output, and where the claim lives in the candidate.

**Candidate:** head `5e74db26684200c99dc88253c4aea1cc3525d020`, base
`ee853666ec98fde08273db0f83dad35f6829b227`. See `PROVENANCE.md` for all six commits.

**Rule zero:** if a claim below cannot be reproduced from the candidate, the claim is
wrong even if the code looks right. Report the reproduction you got, not the one you
expected.

---

## 0. Prepare a database that cannot lie to you

```bash
docker run --rm -d --name pgverify -e POSTGRES_PASSWORD=test \
  -e POSTGRES_DB=test_avenize -p 55440:5432 postgres:15
sleep 12
export PGHOST=127.0.0.1 PGPORT=55440 PGUSER=postgres PGPASSWORD=test PGDATABASE=test_avenize
psql -v ON_ERROR_STOP=1 -f tests/database/ci_shim.sql
python3 scripts/check_migration_apply.py       # expect: Applied 473/473 migrations cleanly.
```

Two traps that produce false results, both hit during authoring:

* `check_migration_apply.py` **refuses** a database that already has `businesses`/`staff`.
  Start empty, or you will record re-run artefacts as failures.
* `verify-local-ci.sh` inherits `PGPORT`. A scratch container on that port makes all DB
  suites report `BLOCKED … Bind for 0.0.0.0:55440 failed`. Unset `PGPORT` before running it.

---

## 1. The three platform suites, in order

```bash
for f in 65_platform_workforce_authorization \
         66_platform_delegation_adversarial \
         67_platform_identity_state_boundary; do
  psql -v ON_ERROR_STOP=1 -f tests/database/$f.sql; echo "$f exit=$?"
done
```

Expected, on the fresh chain:

| Suite | Exit | Assertions | Final line |
|---|---|---|---|
| `65_platform_workforce_authorization` | 0 | 94 | `PLATFORM WORKFORCE AUTHORITY: ALL CHECKS PASSED` |
| `66_platform_delegation_adversarial` | 0 | 86 | `PLATFORM DELEGATION (STAGE 2): ALL CHECKS PASSED` |
| `67_platform_identity_state_boundary` | 0 | 22 | `IDENTITY / EMPLOYMENT / AUTHORITY BOUNDARY: ALL CHECKS PASSED` |

Count assertions yourself; do not accept the totals above:
`psql … 2>&1 | grep -c 'NOTICE:  ok:'`.

Each suite is transactional (`BEGIN … ROLLBACK`). Re-running must give the same result.

---

## 2. The owner's twelve verification items, mapped

| # | Item | Where | How to confirm it is not vacuous |
|---|---|---|---|
| 1 | All 86 assertions | suite `66` | Count them; run twice; both runs identical |
| 2 | Each of the five negative controls | §3 below | Each must FAIL the suite, then PASS after restore |
| 3 | Department-head isolation, incl. direct RPC | `66` G5, G14 | G14 asserts `platform_department_work('finance')` true **and** `('security')` false, and that headship confers no scope |
| 4 | Immediate revocation, suspension, offboarding | `66` G8, G9, G10, G12 | G12 makes the second call from the **same** identity after revocation — no re-login |
| 5 | Employee identity binding and reinstatement | `66` G17, `67` G4 | G17 proves reinstatement restores only never-revoked grants; `67` G4 proves activation flips a waiting grant with the grant row unchanged |
| 6 | Audit attribution uses the delegate's own identity | `66` G16 | Check `actor_email` is the caller's work email, never the owner's |
| 7 | Work assignment does not confer operation | `66` G5, G15 | The assignee's scope is `required_scope`, and G5 shows a non-supervisor cannot even mutate the row |
| 8 | Approval separation and terminal closure | `66` G15 | Assignee→`approved` and →`closed` both raise `22023`; supervisor succeeds; `closed`→`in_progress` raises |
| 9 | Cross-department and cross-tenant isolation | `66` G5, G13 | G13's customer owner is a real `staff` row in a real business |
| 10 | No impersonation or owner-console access from the delegate workspace | `66` G1/G2/G13 + frontend contract test | `tests/frontend/lib/platformDelegationContract.test.ts` asserts the workspace never calls `isRiverwaysAdmin` and never calls `supabase.rpc` |
| 11 | Five states stay separate | suite `67` | G1–G6; G3 is the decisive one |
| 12 | Audit trail immutable | `66` G16 | `UPDATE … platform_admin_audit` must raise `42501` |

---

## 3. The five controls, and one more

Run each sabotage as the database owner, run the suite, confirm it exits non-zero, then
**restore from the file that defines the sabotaged function** and confirm the suite is
green again.

| Control | Sabotage | Must fail at |
|---|---|---|
| 1 | `platform_heads_department` → `auth.uid() is not null` | `66` G5 |
| 2 | `platform_operations_overview` → returns `authorized:true` unconditionally | `66` G1 |
| 3 | `platform_supervises_department` → true | `66` G5 |
| 4 | `platform_employee_detail` → `authorized:true` for any id | `66` G1 |
| 5 | `platform_my_workspace` → a panel for every caller | `66` G1 / G7 / G12 |
| 6 | `platform_current_employee` → drops the `employment_status='active'` filter | `67` G3 |

Controls 1–5 sabotage functions defined in `20261223140000_platform_workforce_panel.sql`.
Control 6 sabotages a function defined in `20261223120000_platform_workforce_authority.sql`.
**Restoring the wrong file leaves the database sabotaged and the next run red** — this
happened during authoring and is why the rule is stated. After each restore, prove it:

```bash
psql -v ON_ERROR_STOP=1 -f supabase/migrations/20261223120000_platform_workforce_authority.sql
psql -v ON_ERROR_STOP=1 -f supabase/migrations/20261223140000_platform_workforce_panel.sql
psql -v ON_ERROR_STOP=1 -f tests/database/66_platform_delegation_adversarial.sql   # exit 0
psql -v ON_ERROR_STOP=1 -f tests/database/67_platform_identity_state_boundary.sql  # exit 0
```

---

## 4. The five-state matrix, checked by hand

Set the JWT stub and ask the same question the suite asks:

```sql
-- as the migration owner, then SET ROLE authenticated
select set_config('request.jwt.claims',
  json_build_object('sub','<user-uuid>','role','authenticated')::text, false);
select public.has_platform_scope('payments.read');
```

| Employee state | Fixture in `67` | Expected |
|---|---|---|
| Registered, never signed in | `never-signed-in@riverways.test` | no scope, no account |
| Invited **with** an account and a live grant | `authonly@riverways.test` | **no scope** (G3) |
| …then activated | same row after `platform_activate_employee` | scope resolves (G4) |
| Active, no grant | `activonly@riverways.test` | no scope (G5, before the grant) |
| Active + grant | `authorised@riverways.test` | scope resolves; suspension removes it (G7) |

If G3 ever passes while returning authority, employment and authority have been collapsed
and the model is wrong regardless of what else is green.

---

## 5. Interface-level checks (necessary, not sufficient)

```bash
npx vitest run tests/frontend/lib/platformDelegationContract.test.ts   # 13 assertions
npx tsc -b --noEmit                                                   # exit 0
npx vite build                                                        # exit 0
npx oxlint                                                            # exit 0 (warnings pre-existing)
```

The contract test asserts shape, not rendering: the workspace derives tabs from
`workspace.panels`, fetches a panel only when the server listed it, calls no RPC directly,
never consults the owner boolean, and states an explicit refusal instead of an empty table.
A reviewer should still open `/platform-workspace` as an unscoped employee and confirm the
refusal screen, because the test cannot see pixels.

---

## 6. Things that must NOT be true, and how to check them

| Must not be true | Check |
|---|---|
| A delegate can read someone else's authority record | `66` G1/G13 — `platform_employee_detail` returns `authorized:false` |
| A grant outlives suspension | `66` G9, `67` G7 — `has_platform_scope` false while the grant row still exists |
| `anon` can reach any panel | `66` G11 — `has_function_privilege('anon', …)` false |
| Internal helpers are client-callable | `66` G11 — `platform_heads_department` / `platform_employee_is_active` |
| An assignee can approve their own work | `66` G15 — raises `22023` |
| The audit trail can be rewritten | `66` G16 — raises `42501` |
| `invited` implies an invitation was sent | `67` G6 — asserts no invitation table, no `invited_at`, no token column |
| The frontend can widen authority | frontend contract test — no `supabase.rpc`, no owner-boolean read |

---

## 7. What this candidate does not do

Stated so verification does not have to discover it:

* **No invitation flow.** `employment_status='invited'` has no token, no email, no
  acceptance step. `67` G6 asserts this absence deliberately.
* **No quality measurement** of delivered work. Overdue/open counts are facts; "quality"
  is not measurable from current data.
* **No customer-facing commands** — no refund, plan-off, entitlement grant, view-as or
  sign-out-everywhere. This stage built the authority model those commands will need.
* **No universal search, multi-entity or mobile** delegate surface.
* **No production effect.** Nothing was applied, pushed, merged or deployed.

---

## 8. Reviewer's statement to produce

For each of the twelve items: reproduced (yes/no), the command used, the output observed,
and any divergence from this brief. A claim that a control "should" fail is not evidence
that it did. If an item could not be reproduced, say so and stop — a partial certification
is more useful than a generous one.
