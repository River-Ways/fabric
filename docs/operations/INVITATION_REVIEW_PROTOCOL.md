# Invitation Review Protocol

**Reviewer must not be the implementation author.**

Status of the work under review: **AUTHOR VERIFIED**. It is not
`INDEPENDENTLY VALIDATED` and must not be recorded as such until this protocol
has been executed by someone other than the author.

Reading the tests and agreeing with their assertions does **not** satisfy this
protocol. The mutations and the concurrency race must be reproduced.

---

## Reviewer checklist

Work in this order. **Step 0 is a gate**: if it does not exit 0, stop and
re-establish the frozen target before reading anything else.

| # | Step | Section |
|---|---|---|
| 0 | `scripts/check_invitation_freeze.sh` must exit **0** | §0 |
| 1 | Verify the exact frozen SHA **and** tree hash | §0 |
| 2 | Inventory every change against the frozen baseline | §0.1 |
| 3 | Review each migration and source change | §0.1 |
| 4 | Build the database from scratch; report baseline failures separately, including #961 | §1.1 |
| 5 | Execute invitation suites 65–70 | §2 |
| 6 | Repeat the mutations | §3 |
| 7 | Reproduce concurrency with two independent sessions | §4 |
| 8 | Compare full-row fingerprints and residue | §4 |
| 9 | Review revocation and duplicate-invitation behaviour | §5, §6 |
| 10 | Return a per-test verdict, evidence and discrepancies | §8 |

---

## 0. Frozen artifact set

| Item | Value |
|---|---|
| Branch | `docs/acceptance-register` (PR #959) |
| Frozen at commit | `0e747f650d481fe860a4a9af28d5bf676a07181c` |
| Base | `ee853666ec98fde08273db0f83dad35f6829b227` (merge-base with `main`) |

Files under review:

```
supabase/migrations/20261217130000_invoice_rpc_optional_business_scope.sql
supabase/migrations/20261217140000_task_contact_link_and_notifications.sql
tests/database/65_invoice_rpc_optional_business_scope.sql
tests/database/66_customer_one_journey_step4.sql
tests/database/67_customer_one_step10_first_activity.sql
tests/database/68_customer_one_step5_auth_session.sql
tests/database/69_customer_one_followup_workflow.sql
tests/database/70_customer_one_invitation_acceptance.sql
src/lib/businessOS.ts
src/pages/Tasks.tsx
scripts/verify-local-ci.sh
```

**The implementation and the test suites are frozen.** Any change to them
invalidates this review and must restart it. Documentation commits after the
frozen commit are permitted.

Run the guard — it **exits non-zero** on any change and covers every frozen path,
including the application source and the CI script:

```bash
scripts/check_invitation_freeze.sh          # exit 0 = intact, 1 = moved, 2 = cannot tell
```

Equivalent explicit form, if you prefer not to trust a script:

```bash
git diff --exit-code 0e747f6 -- \
  'supabase/migrations/20261217130000*' 'supabase/migrations/20261217140000*' \
  'tests/database/65*' 'tests/database/66*' 'tests/database/67*' \
  'tests/database/68*' 'tests/database/69*' 'tests/database/70*' \
  'src/lib/businessOS.ts' 'src/pages/Tasks.tsx' 'scripts/verify-local-ci.sh'
```

Note the deliberate choices: `--exit-code` (not `--stat`, which succeeds whether
or not anything changed), **no `..HEAD`** (so uncommitted and staged edits are
caught too — a commit-to-commit diff silently reports "intact" while the files on
disk differ), and the full path list from §0.

**Exit codes**

| Code | Meaning |
|---|---|
| 0 | intact — frozen paths match the pinned commit, working tree clean for them |
| 1 | a frozen artifact changed (staged or unstaged) |
| 2 | the frozen commit is not present — a shallow clone cannot verify a freeze |
| 3 | the reference is not the pinned commit (wrong SHA, or the pinned tree does not match) |

**Why there are two pins.** A single commit constant compared against itself
proves nothing: edit the constant and both sides move together, so the check still
agrees. The guard therefore also pins the commit's **tree hash**, which is
content-addressed over every file in it. Pointing the constant at a different
commit — including a later commit that modified a frozen file — changes the tree
and fails with exit 3.

**Negative-tested matrix** (all reproduced by the author):

| Case | Exit |
|---|---|
| clean tree | 0 |
| unstaged edit to `src/pages/Tasks.tsx` | 1 |
| **staged** edit to the same file | 1 |
| constant repointed at a real later commit | **3** (tree mismatch) |
| non-existent SHA | 2 |
| target ref that does not contain the frozen commit | 3 |
| restored | 0 |

### 0.1 Artifact inventory (for reviewer item 1)

Base `ee85366` → frozen `0e747f6`. Read the diffs, not just the summary:

```bash
git diff ee85366..0e747f6 -- supabase/migrations/20261217130000_invoice_rpc_optional_business_scope.sql
git diff ee85366..0e747f6 -- supabase/migrations/20261217140000_task_contact_link_and_notifications.sql
git diff ee85366..0e747f6 -- tests/database/
```

| File | Lines | What it is |
|---|---|---|
| `20261217130000_invoice_rpc_optional_business_scope.sql` | +76 | Re-declares `create_invoice` and `record_invoice_payment` so an optional `p_business_id` resolves before `assert_business_access` |
| `20261217140000_task_contact_link_and_notifications.sql` | +224 | `tasks.contact_id` + same-business trigger; `notify_task_activity` trigger; `contact_activity` RPC; `notifications.dedupe_key` |
| `tests/database/65_…` | +131 | Invoice RPC regression, 4 cases, 2 negative controls |
| `tests/database/66_…` | +61 | Journey step 4: business + owner membership |
| `tests/database/67_…` | +145 | Journey step 10: first activity + tenant negatives |
| `tests/database/68_…` | +132 | Journey step 5: session boundary, 7 cases |
| `tests/database/69_…` | +201 | Follow-up workflow: 9 steps + 6 negative controls |
| `tests/database/70_…` | +305 | Invitation acceptance, 13 cases |
| `src/lib/businessOS.ts` | +21 | `fetchContactActivity` wrapper |
| `src/pages/Tasks.tsx` | +41 | Customer selector + customer on the task row |

Not part of this review, listed only so the diff is not misread:
`docs/operations/ACCEPTANCE_REGISTER.md` (the register), `scripts/check_acceptance_register.py`
(its validator), `scripts/verify-local-ci.sh` (+1 line wiring the validator),
`.github/workflows/ci.yml` (job), `AGENTS.md` (session log).

Two things a source reviewer should scrutinise:

1. `20261217130000` is a re-declaration generated from the live function
   definition. Diff it against the prior definition and confirm **only** the
   business-resolution ordering changed — nothing about authorization.
2. `notify_task_activity` swallows every exception and returns `NEW`, so a
   notification failure cannot block a task write. Confirm that this cannot mask
   an authorization failure, and that it cannot loop.

---

## 1. Environment

- PostgreSQL **15** (the author used `postgres:15.20` in Docker).
- Run every suite as a **non-superuser** `authenticated` role. The suites do this
  internally, but a reviewer who "simplifies" by running as `postgres` will get
  false passes, because **the superuser bypasses RLS**.
- `tests/database/ci_shim.sql` provides `auth.uid()`, `auth.users`, and the
  `anon` / `authenticated` / `service_role` roles.

### 1.1 Build the database from the chain — do not trust a template

**Limitation of the author's evidence, stated plainly:** the author cloned a
database that had been built once from the migration chain. Cloning a template is
not the same as applying the chain from scratch. The reviewer must build at least
one database from scratch:

```bash
docker run --rm -d --name rev-pg -e POSTGRES_PASSWORD=test -e POSTGRES_DB=review postgres:15
# wait for readiness, then:
for f in tests/database/ci_shim.sql $(ls supabase/migrations/*.sql | sort); do
  psql -h localhost -U postgres -d review -v ON_ERROR_STOP=1 -q -f "$f" || echo "FAILED: $f"
done
```

Record the exact count of migrations applied and any failures. Pre-existing
failures unrelated to these two files are expected on a bare `postgres:15`; the
two files under review must apply **cleanly at their real sort position**.

Two opposite errors to avoid, and both must be stated in the report:

- **Do not** attribute a pre-existing chain failure to the invitation work. It is
  not evidence against these files.
- **Do not** conclude the migration chain is healthy. It is not. The fresh-chain
  failure is tracked separately as **#961** and remains an open blocker; `ONB-15`
  ("database migration verification") stays unsatisfied until it is closed. A
  green invitation review is silent on whether a production database can be built
  from the chain.

---

## 2. Execute the suites

Run in order, each with `-v ON_ERROR_STOP=1`. Every suite must exit 0 and print
its PASS notice.

```bash
for f in 65 66 67 68 69 70; do
  psql ... -f tests/database/${f}_*.sql
done
```

Then run `70` a **second time** (it must be re-runnable) and repeat the whole set
on a second fresh database.

Record: exit code, PASS line, and any NOTICE lines.

---

## 3. Mutations — the core of this review

For each mutation: copy the database, replace the guard in `accept_invite`, run
`db:70`, and record **which case fails**.

`accept_invite` has two overloads; you want the one whose arguments contain
`p_staff_name`:

```sql
select pg_get_functiondef(p.oid) from pg_proc p
where p.proname='accept_invite'
  and pg_get_function_arguments(p.oid) like '%p_staff_name%';
```

### M1 — email binding (must be DETECTED)

Replace exactly:

```sql
IF lower(btrim(v_invite.email)) IS DISTINCT FROM lower(btrim(v_user_email)) THEN RAISE EXCEPTION 'Email mismatch - use the invited email address'; END IF;
```

with:

```sql
IF false THEN NULL; END IF;
```

Expected: **case 8 fails** with
`STEP8 FAIL: wrong refusal - expected email mismatch`.

### M2 — expiry filter (must be DETECTED)

Remove this fragment from the invite lookup:

```sql
AND (i.expires_at IS NULL OR i.expires_at>now())
```

Expected: **case 7 fails** with `STEP7 FAIL: an expired invite was accepted`.

### M3 — both reuse guards (must be DETECTED)

Remove **both**, in this order:

1. Delete `AND i.used=false` from the invite lookup.
2. Change `WHERE id=v_invite.id AND used=false` to `WHERE id=v_invite.id`.

Expected: **case 5 fails** with
`STEP5 FAIL: an accepted invite was reusable`.

> If you remove only the first and the suite still passes, that is **correct** —
> reuse has two independent layers. It is not a discrepancy.

### M4 — single reuse guard only (must be NOT DETECTED)

Remove only `AND i.used=false` and leave the conditional `UPDATE` intact.

Expected: suite **still passes**. This confirms defence in depth and confirms that
M3, not M4, is the meaningful mutation.

### Mutation record

| Mutation | Expected | Observed | Case that failed |
|---|---|---|---|
| M1 email | DETECTED | | |
| M2 expiry | DETECTED | | |
| M3 both reuse guards | DETECTED | | |
| M4 single reuse guard | NOT detected | | |

---

## 4. Concurrency race

The race window is too small to hit reliably, so widen it deterministically with a
temporary `BEFORE INSERT` trigger. This is a test harness, not a product change —
do it on a scratch database.

```sql
CREATE OR REPLACE FUNCTION public.test_slow_staff_insert() RETURNS trigger
LANGUAGE plpgsql AS $f$ BEGIN PERFORM pg_sleep(1.5); RETURN NEW; END $f$;

CREATE TRIGGER trg_test_slow BEFORE INSERT ON public.staff
  FOR EACH ROW WHEN (NEW.email = 'conc-invitee@example.test')
  EXECUTE FUNCTION public.test_slow_staff_insert();
```

Fixture: one business, one owner staff row, one invitee `auth.users` row, and one
unused invite for `conc-invitee@example.test` with a known 64-character token.

Launch two sessions **concurrently**, each doing:

```sql
SET request.jwt.claims='{"sub":"<invitee-uuid>"}';
SET ROLE authenticated;
SELECT count(*) FROM public.accept_invite('<token>');
```

Record both outcomes, then verify:

The loser's transaction must leave **no residue anywhere**, not just no extra
membership. Capture row counts for the invitee's business immediately before the
race and again after, and confirm the delta is exactly the winner's contribution:

```sql
select 'staff' t, count(*) from public.staff where business_id = :biz
union all select 'invites',      count(*) from public.invites where business_id = :biz
union all select 'channel_members', count(*) from public.channel_members cm
           join public.staff s on s.id = cm.staff_id where s.business_id = :biz
union all select 'notifications', count(*) from public.notifications where business_id = :biz
union all select 'business_events', count(*) from public.business_events where business_id = :biz
union all select 'audit_logs',   count(*) from public.audit_logs where business_id = :biz;
```

| Check | Expected |
|---|---|
| `staff` rows for the invitee | exactly **1** |
| `invites` rows with `used = true` | exactly **1** |
| `channel_members` rows | only the winner's |
| `notifications`, `business_events`, `audit_logs` | no row attributable to the losing transaction |
| Loser's error | unique violation on `staff_business_id_user_id` |

Counts alone are not sufficient: **equal counts can conceal a delete replaced by
an insert.** Capture a row-identity fingerprint per table before and after, not
just a count:

An ID-only fingerprint detects rows appearing or disappearing but **not** a
change to a column while the ID stays the same — and the columns that matter most
here are exactly the ones that change without the ID changing: an invitation
becoming consumed, a membership's role being rewritten, a notification being
re-pointed at a different recipient.

So fingerprint the **whole row**, and record the fields that carry the meaning:

```sql
-- run BEFORE the race and again AFTER. Do not clean up residue between snapshots.
select 'staff' t, count(*),
       coalesce(md5(array_agg(s::text order by s.id)::text), 'EMPTY') content_fp
  from public.staff s where s.business_id = :biz
union all
select 'invites', count(*),
       coalesce(md5(array_agg(i::text order by i.id)::text), 'EMPTY')
  from public.invites i where i.business_id = :biz
union all
select 'channel_members', count(*),
       coalesce(md5(array_agg(cm::text order by cm.id)::text), 'EMPTY')
  from public.channel_members cm join public.staff s on s.id = cm.staff_id
 where s.business_id = :biz
union all
select 'notifications', count(*),
       coalesce(md5(array_agg(n::text order by n.id)::text), 'EMPTY')
  from public.notifications n where business_id = :biz
union all
select 'business_events', count(*),
       coalesce(md5(array_agg(e::text order by e.id)::text), 'EMPTY')
  from public.business_events e where e.business_id = :biz
union all
select 'audit_logs', count(*),
       coalesce(md5(array_agg(a::text order by a.id)::text), 'EMPTY')
  from public.audit_logs a where a.business_id = :biz;
```

`row::text` covers every column, so no field is silently excluded — including
`NULL` columns, which are represented rather than dropped.

**Three details that make the comparison sound** (each verified against
PostgreSQL 15, not assumed):

1. **Deterministic order.** Every aggregate is ordered by a unique key (`id`).
   Without it, `array_agg` returns rows in arbitrary order and two identical
   datasets can hash differently.
2. **Empty tables need a sentinel.** Both `string_agg` and `array_agg` return
   `NULL` over zero rows, so `md5(...)` is `NULL`. In SQL, `NULL = NULL` is
   `NULL` — not true — so an empty-vs-empty comparison evaluates as neither equal
   nor different. `coalesce(..., 'EMPTY')` makes emptiness a stable value.
   **Never compare fingerprints with a bare `=` or `<>` unless the sentinel is
   present.**
3. **Array, not string, aggregation.** `string_agg(row::text, '|')` is ambiguous
   if a column can contain `|`; `array_agg(...)::text` quotes each element, so
   different row sets cannot concatenate to the same string.

**Demonstrated, not asserted** (PostgreSQL 15.20, author's environment):

| Check | Result |
|---|---|
| Two consecutive snapshots of the same data | identical fingerprints |
| A business with zero notifications | `0 \| EMPTY` — sentinel present, not `NULL` |
| One column changed on one row, row count unchanged | `5 \| 7a69d040…` → `5 \| 78189bdb…` — **detected** |
| Same transaction rolled back | back to `7a69d040…` |

The third row is the property that matters: an ID-only fingerprint would have
reported `5` rows unchanged and shown nothing.

**Scope of the hash.** `md5` is used here as a *practical change-detection
fingerprint*, not as a cryptographic integrity guarantee. Its job is to catch
unexpected mutation — a row rewritten, an invitation consumed twice, a
notification re-pointed at another recipient — not to resist someone deliberately
constructing a collision. If this fingerprint is ever relied on against an
adversary with write access, replace it with SHA-256 and treat the database as
untrusted; at that point the question is no longer "did something change" but
"who changed it and were they authorised", which this query cannot answer.

Record, per table: before count, before content fingerprint, after count, after
content fingerprint, and **which before-rows are still present**. Then check the
specific fields that define correctness:

| Domain | Fields that must be exactly as expected |
|---|---|
| Invitation consumption | `invites.used`, `invites.used_at` — set once, by the winner only |
| Membership identity | `staff.user_id`, `role`, `member_kind`, `email` — one row, matching the invite |
| Notification delivery | `notifications.user_id`, `type`, `entity_id` — recipient and type unchanged for pre-existing rows |

An unchanged count with a changed content fingerprint means a row was rewritten.
A before-row that is gone means a lost write. Either is a **partial commit** —
report it, do not clean it up.

If any table shows a row that cannot be attributed to the winner, or a before-row
that is gone, that is a **partial commit** and a serious finding — report it, do
not clean it up.

The author's finding: the one-membership guarantee comes from the
`staff(business_id, user_id)` **unique constraint**, not from the function's
`Already a member` pre-check, which is not concurrency-safe on its own. Confirm or
refute that by inspecting which error the loser received.

---

## 5. Revocation and expired/revoked/reused behaviour

Covered by `db:70` case 13, but verify independently:

- a plain `staff` member calling `revoke_invite` → refused `42501`
- an owner calling it → returns true
- the revoked token → refused at acceptance
- an **already-used** invite → `revoke_invite` returns false (cannot revoke)
- an expired invite → refused, and no staff row is created
- a used invite → refused (case 5, now isolated by removing the membership first)

Note for the record: `revoke_invite` **DELETEs** the row. Revocation therefore
leaves no audit trail. Confirm this and record it as a follow-up defect.

---

## 6. ONB-8.6 — pending duplicate invite (NOT YET EXECUTED)

The author did not execute this and does **not** claim it. The guard exists in
`create_invite`. Execute it:

1. As owner, `create_invite(p_email => 'dup@example.test')` → succeeds.
2. As owner, call it again for the same email → expect
   `A pending invite already exists for this email` (`23505`).
3. Confirm exactly **one** unused invite row exists for that email.
4. Consume the first invite, then call `create_invite` again for the same email.
   Record whether a new invite is allowed once the first is used (this defines
   whether re-invitation after a consumed invite works).

Record the outcome against `ONB-8.6`.

---

## 7. Known results — not discrepancies

State these in your report so they are not mistaken for new findings:

| Observation | Status |
|---|---|
| Seat limit returns a NULL token from `create_invite` | Known; caller must check `p_seat_available` |
| `invites.token` stored in clear, `token_hash` unused | Known; repair proposal recorded, not applied |
| Losing concurrent request gets a raw unique violation | Known; fail-closed, poor UX |
| `revoke_invite` deletes, leaving no audit trail | Known; follow-up defect |
| Case 5 previously passed for the wrong reason | Corrected before the freeze; M3 proves it |

---

## 8. Required report format

The report must contain, in this order:

1. **Reviewer identity** and confirmation that you are not the author.
2. **Environment**: PostgreSQL version, container image, OS.
3. **Commit SHA** reviewed, and the output of the §0 freeze check.
4. **Migration build**: count applied, failures, and confirmation that the two
   files under review applied cleanly at their sort position.
5. **Suite results**: per-suite exit code and PASS line, both runs, both databases.
6. **Mutation table** from §3, with the exact command used for each.
7. **Concurrency table** from §4, with both session outputs.
8. **Revocation results** from §5.
9. **ONB-8.6 outcome** from §6.
10. **Discrepancies**, each with: what was expected, what happened, the command,
    and the raw output. **Do not modify the implementation or the tests to make a
    discrepancy disappear** — report it and reopen the requirement.
11. **Exception-handler finding.** State explicitly whether
    `notify_task_activity`'s broad `EXCEPTION WHEN OTHERS` handler can mask a
    genuine failure, and whether a swallowed notification error is distinguishable
    from a successful send. Do not treat "notifications are non-blocking" as
    automatically safe — that is the claim under review, not the justification.
12. **Verdict**: for each of `db:65`–`db:70`, one of
    `REPRODUCED` / `NOT REPRODUCED` / `PARTIALLY REPRODUCED`.

A verdict of `REPRODUCED` on all six is what moves them from AUTHOR VERIFIED to
INDEPENDENTLY VALIDATED. Nothing else does.
