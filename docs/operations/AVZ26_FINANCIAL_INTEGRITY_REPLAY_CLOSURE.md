# AVZ-26 — Financial Integrity, Replay Convergence and PostgreSQL 17 Closure

Status: **locally verified, NOT release-certified.** No push, PR update, merge,
rebase, deploy, production write or migration application to any live database.

Base: `1fb8f88c7fe75e3e50b7be00b1b111ed6c2954d0` (branch
`avz26/financial-integrity-replay-closure`).

### Scope of the verification claims in this document

Two different verdicts exist in this workstream and they must not be conflated:

| Verdict | Scope | Status |
|---|---|---|
| `AVENIZE GOVERNANCE … RELEASE APPROVED, 0 blocking failures` | the governance gate suite only (`scripts/governance/`) — includes the replay-safety, return-type, contract, pricing and UX-static checks | **PASS**, scoped to governance |
| Overall Avenize release approval | product, browser, CI and independent assurance | **NO-GO — not certified** |

The governance verdict is a statement about the governance checks, **not** a
release approval. Overall release remains NO-GO while the following are
outstanding: WebKit UX verification on a correctly provisioned environment
against this exact SHA, exact-SHA CI certification, and independent review.

### Achievement index

All six achievements are present. The earlier draft listed Achievement 5 before
Achievement 4; the sections are now in order. This index is the authoritative
map.

| # | Achievement | Section | Status |
|---|---|---|---|
| 1 | `integrity_rules` replay mutation | §2 | **Locally resolved** (repaired, not approved) |
| 2 | Permanent financial ledger suite | §3 | **PASS** — PG15 + PG17; found 3 defects, all repaired (§11) |
| 3 | PostgreSQL 17 verification | §4 | **PASS** |
| 4 | Security-sensitive return-type repairs | §5 | **Locally complete** for the 2 latent conflicts |
| 5 | Advance the permanent replay-safety gate | §6 | **PASS** (gate was blind; fixed) |
| 6 | Integrated, locally verified result | §8, §11.4 | **Local only** — not release-certified |

The three defects the ledger and authorization suites exposed are recorded in
§11: the un-attached journal-balance control (§11.1), the expense-approval audit
timestamp (§11.2), and the `get_events_in_range` privilege (§11.3, owner
decision required).

---

## 1. Headline

The migration chain now **converges**: applying it a second time leaves the
database in the state the first application produced, across all 543 tables and
775 functions. Two defects that made this false were repaired, and both were
invisible on a first application:

1. **A privilege regression in the unsafe direction.** A fresh deployment left
   `transition_demand`, `cleanup_expired_rate_limits` and `log_security_event`
   executable by `PUBLIC` and `anon`; only a replay removed the grant. The
   untested path was the secure one.
2. **`SECURITY DEFINER` lost on `user_is_admin`** on a fresh deployment.

The replay gate that measures this was also **blind to the defect it exists to
catch** — silent seed duplication — and is now fixed.

---

## 2. Achievement 1 — the `integrity_rules` mutation is resolved

### What actually changed

AVZ-25 observed "A → B → B" and asked which of 1,230 rows moved. The answer:

| | rule rows | `contract_status` |
|---|---|---|
| pass A (1 apply) | 1207 | **1207 NULL** |
| pass B (2 applies) | 1207 | 4 NULL + **1203 `registered`** |

**No row was added or removed.** The rule set is byte-identical between HEAD and
the working tree (1203 contract rules + 4 non-contract). What changed was one
column on 1203 rows: `NULL` → `'registered'`.

### Why, and whether it is intended

`20260822160000_contract_integrity_seed.sql` is a **migration**, so it runs on
every application. Its `INSERT ... ON CONFLICT DO UPDATE` sets
`contract_status = 'registered'` — but `contract_status` is added by
`20260822140000`, a **later** file. On a first application the column does not
exist, the statement fails, and the prune `DELETE` that follows never runs. On a
replay the column exists and all 1203 rows flip.

The intended state is `'registered'` — the contract rules are registered
contract-managed rules, and `run_integrity_scan()` keys on that value to decide
which findings auto-resolve. The bug was **not** that the value is wrong; it was
that a fresh deployment never reached it.

### The fix

The seed is made self-contained: it asserts the column (`add column if not
exists`) and sets `contract_status` in the `INSERT`, so the first application
already produces the converged state. This is a **repair of unintended
behaviour**, not an approved data change, so `known_data_changes` stays empty.

### Tenant rules are preserved

The prune is filtered by `rule_key like 'contract\_%' escape '\'`, so
non-contract (tenant/operator-authored) rules are never touched. Verified: 4
non-contract rules survive, and a tenant rule inserted before the prune survives
it.

### Evidence

`tests/database/47_contract_seed_convergence.sql` — registered in `ci.yml` and
`scripts/verify-local-ci.sh`:

- every contract rule is `registered` after **one** application;
- no duplicate `rule_key`;
- tenant rules survive the prune;
- a duplicated seed row is detectable by row count (the negative control).

**Negative control executed:** against the pre-AVZ-25 seed the suite fails with
`LEDGER/SEED FAIL: 1203 contract rules are not registered after one application
(the seed is not self-contained — contract_status was not set)`. Against the
fixed seed it passes.

---

## 3. Achievement 2 — permanent financial ledger suite

`tests/database/45_financial_ledger_posting.sql` — 10 behaviours, 8 negative
controls, **PASS on PostgreSQL 15 and PostgreSQL 17**:

invoice posting creates the journal entry · debits equal credits · staff
attribution resolves to the correct staff UUID · business attribution correct ·
cross-business posting rejected (NEGATIVE) · duplicate posting creates no
duplicate journal · concurrent postings succeed with unique numbers · failed
posting rolls back cleanly (NEGATIVE) · missing staff identity fails closed ·
journal numbers unique and non-null.

`tests/database/46_financial_ledger_concurrency_evidence.sql` — 8 concurrent
postings, 8 unique journal numbers, zero duplicates, zero leaked locks, on both
versions.

---

## 4. Achievement 3 — PostgreSQL 17

| | PG 15 | PG 17 |
|---|---|---|
| fresh apply | 468 ok / 0 failed | 468 ok / 0 failed |
| replay | 379 ok / 89 failed | 379 ok / 89 failed |
| replay failure set | 89 | **89 — identical set** |
| replay gate verdict | PASS | PASS |
| tables / functions compared | 543 / 775 | 543 / 777 |
| findings | 0 | 0 |
| ledger suite | PASS | PASS |
| concurrency (8 postings) | 8 unique / 0 dup | 8 unique / 0 dup |

`NULLS NOT DISTINCT` is present and identical on both versions
(`commercial_prices_product_code_currency_billing_cycle_regio_key`).

The two versions are recorded separately; neither result substitutes for the
other.

---

## 5. Achievement 4 — return-type repairs

`scripts/check_replay_return_types.py` reports **OK — no unrepaired return-type
replacement**. The two latent 42804 conflicts (`get_invite_info`,
`get_my_channels`) are closed with signature-qualified `DROP`s. Verified
non-vacuous: exit 1 without the DROP, exit 0 with it.

---

## 6. Achievement 5 — the replay gate, and the bug in it

`scripts/check_replay_safety.py` + `scripts/replay_safety_baseline.json` +
`scripts/replay_safety_acceptances.json`, registered as
`check_replay_safety()` in `scripts/governance/checks.py`.

It detects: first-application failure · replay failure · silent seed
duplication · content mutation · unexpected table add/remove ·
security-attribute drift (SECURITY DEFINER, volatility, search_path, effective
privileges).

### Three defects found and fixed in the gate itself

1. **Line-based counting** reported false row growth on tables holding
   multi-line text. Rows are now read as one line of JSON each.
2. **Raw `proacl` comparison** produced ~334 phantom drifts (a NULL acl and an
   explicitly-spelled default PUBLIC grant mean the same thing). Now compares
   **effective privilege** via `has_function_privilege()` for the four roles the
   app uses.
3. **`snapshot()` counted distinct keys, not rows.** On a table with no unique
   constraint, two rows sharing the identity column collapse into one entry — so
   **silent duplication was invisible**. This was the gate's core purpose.
   Counting is now exact (`len(rows)`).

The third was found by running a deliberate duplication control against the
gate and watching it pass. **A control that passes when it must fail is the
finding.** After the fix the same control fails with
`row_count_changed: avz26_neg_control 1 -> 2 rows on replay`.

The self-test now carries a scope note: it exercises the comparator on synthetic
snapshots and cannot cover `snapshot()`; that is covered end-to-end by suite 47.

---

## 7. What was repaired in the migration chain

`supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzz_replay_convergence_closure.sql`
(sorts last, so nothing can undo it). Each fix targets a guard that no-ops on a
first pass because the object it depends on does not exist yet:

| object | fresh apply (before) | after |
|---|---|---|
| `transition_demand(uuid,text,text)` | PUBLIC + anon execute | neither |
| `cleanup_expired_rate_limits()` | PUBLIC + anon execute | neither |
| `log_security_event(...)` | PUBLIC execute | anon only (by design) |
| `user_is_admin(uuid)` | not SECURITY DEFINER | SECURITY DEFINER |
| `guard_handoff_status_transition()` | auth grant path-dependent | pinned |
| `pricing_opportunities` / `profitability_leakage` / `mark_chat_conversation_read` | search_path path-dependent | pinned, `public, pg_temp` |
| 201 functions | `service_role` grant path-dependent | granted |

`log_security_event` deliberately keeps `anon`: the login page must log
pre-auth failures, and `zzz_auth_protocol_repair.sql` grants it to `anon` on
purpose.

Convergence is reached by **tightening** — every normalisation takes the
stricter of the two observed states.

---

## 8. Verification record

| gate | result |
|---|---|
| replay gate, PG 15 | **PASS** — 543 tables, 775 functions, 0 findings |
| replay gate, PG 17 | **PASS** — 543 tables, 777 functions, 0 findings |
| gate self-test | PASS (non-vacuous) |
| duplication negative control | **FAIL** (correct) — `1 -> 2 rows on replay` |
| contract-seed negative control | **FAIL** (correct) — 1203 rules unregistered |
| ledger suite | PASS — 10 behaviours + 8 negative controls |
| ledger concurrency | PASS — 8/8 unique, 0 duplicates |
| return-type gate | OK |
| `tsc -b --noEmit` | 0 |
| contract manifest | deterministic (regeneration → no diff) |
| DB suites, clean replayed chain | 42 PASS / 10 FAIL |
| UX gate, chromium | **33/33 PASS**, 0 failures |
| UX gate, WebKit (Mobile Safari) | **NOT PERFORMED — gate incomplete** |
| exact-SHA CI certification | **OUTSTANDING** |
| independent review | **OUTSTANDING** |

### WebKit is not counted as passed

The local UX gate ran 33 chromium tests green and 0 failures. Every WebKit
(Mobile Safari) test aborted at `browserType.launch` with *"Host system is
missing dependencies to run browsers"* — `libgstreamer-1.0.so.0`,
`libgtk-4.so.1`, `libgraphene-1.0.so.0`, `libicu*.so.76`, `libxslt.so.1`,
`libevent-2.1.so.7`. `sudo npx playwright install-deps webkit` exits 100 in this
container and does not resolve them.

This is an environmental failure, and the environmental explanation is **not**
evidence of browser compatibility. This commit changes **zero** `src/` files
(verified: `git show --stat HEAD | grep -c '^ src/'` → 0), which bounds the
risk but does not discharge the check. **WebKit must be run in a correctly
provisioned environment against this exact candidate SHA.** It is a separate
closure item, not absorbed into the replay-safety PASS.

**The 10 DB-suite failures are pre-existing and unrelated.** The same sequential
run on the unmodified chain produces the **identical** 10 failures. They are
missing local extensions (`pgTAP` `plan()`, `pg_net`) and inter-suite fixture
collisions, each of which passes when run on its own; none of the 10 is in the
CI gate's `db_specs`. The replay failure set is also **identical** (89 files,
zero added, zero removed) before and after this change.

---

## 9. Files

New migrations (all sort last, after `998_create_all_missing_tables.sql` and the
`zz*` closures, so no blanket `GRANT` can override them):

- `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzz_replay_convergence_closure.sql`
- `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzz_wire_posted_journal_balance_control.sql`
- `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzz_expense_approval_idempotency_closure.sql`
- `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzz_events_range_privilege_closure.sql`

New scripts / gates:

- `scripts/check_replay_safety.py`
- `scripts/replay_safety_baseline.json`
- `scripts/replay_safety_acceptances.json` (**empty `tables` map** — no acceptance exception)
- `scripts/check_replay_return_types.py`

New tests:

- `tests/database/45_financial_ledger_posting.sql`
- `tests/database/46_financial_ledger_concurrency_evidence.sql`
- `tests/database/47_contract_seed_convergence.sql`
- `tests/database/48_financial_ledger_extended.sql`
- `tests/database/49_events_range_authorization.sql`

Modified: the contract seed, `ci.yml` (replay-safety + tests 48/49),
`verify-local-ci.sh` (replay-safety wiring + tests 48/49), `governance/checks.py`,
`governance/avenize_governance.py`, `generate_contract_manifest.py`, the two
signature-qualified DROP files, and the regenerated contract manifest.

Full sha256 checksums for every artifact above are recorded in
`.artifacts/AVZ26_EVIDENCE_MANIFEST.txt`.

---

## 10. Open, and explicitly not done

- **The 89 replay failures** are recorded as a ratchet in
  `scripts/replay_safety_baseline.json`, not accepted as correct. They are
  legacy non-idempotency (`CREATE TABLE` without `IF NOT EXISTS`,
  `CREATE POLICY`/`CREATE TRIGGER` without a `DROP`). None mutates content —
  proven by the 543-table comparison reporting 0 mutations. The list only fails
  the gate on **growth**.
- **P2 return-type repairs** beyond the two closed here are not attempted.
- **`get_quote_by_token` and `respond_to_quote` are NOT covered by a
  guard-presence assertion.** They are token-scoped, not membership-scoped: they
  take a `p_token` and authorize by possession of an unguessable token, not by
  the caller's `staff` membership. Test 20 covers their signatures, privileges
  and least-data behaviour, but the "no unguarded tenant RPC is reinstalled"
  claim made for `get_events_in_range` (test 49) does **not** extend to them.
  They are explicitly outside the claims made for tenant-membership enforcement.
- **WebKit UX verification — NOT PERFORMED.** Environmental (missing OS
  libraries); does not establish browser compatibility. Must be run against this
  exact SHA in a correctly provisioned environment. Separate closure item.
- **Exact-SHA CI certification — OUTSTANDING.**
- **Independent review — OUTSTANDING.**
- `is_business_member` is not SECURITY DEFINER on either pass — consistent, so
  not a convergence defect, but worth a separate look.

---

## 11. Final pass — two further ledger defects and one privilege gap

The permanent suite is only worth its runtime if it finds things. Extending it
beyond the posting happy path (`tests/database/48_financial_ledger_extended.sql`,
5 behaviours + 7 negative controls) found two real defects, and the
authorization regression for the return-type repairs
(`tests/database/49_events_range_authorization.sql`) found a third.

### 11.1 A database balance control that was declared and never attached

`20260909115925_operational_hardening_20260909120000.sql` declares

```sql
create or replace function public.assert_posted_journal_entry_balanced() ...
drop trigger if exists trg_assert_posted_journal_entry_balanced
  on public.journal_entries;
```

and no migration anywhere **creates** that trigger. The `drop` is a no-op on
every application, the function is dead code, and there is no database-level
guarantee that an entry marked `posted` balances. The guard inside
`avenize_post_journal_entry` protects one primitive, not the invariant.

Repaired by `zzzzzzzzzzzzzzzzzzzzzzzzzz_wire_posted_journal_balance_control.sql`
as a `DEFERRABLE INITIALLY DEFERRED` constraint trigger. That is load-bearing:
both posting primitives insert the `journal_entries` header with
`status = 'posted'` and insert `journal_lines` **afterwards**, so a plain
`AFTER INSERT` trigger would fire before any line exists and reject every
legitimate posting. The deferred form fires at `COMMIT`, after the lines are
present, and still inside the posting transaction.

Verified: unbalanced `posted` insert rejected; balanced `posted` insert accepted;
the trigger survives replay (idempotent drop-then-create).

### 11.2 Expense approval rewrote its own audit field

`approve_expense_claim` ran its `UPDATE` unconditionally, so approving an
already-approved claim re-stamped `approved_at` with the second call's time.
`approved_at` is the record of *when* approval happened; overwriting it destroys
that fact.

Repaired by `zzzzzzzzzzzzzzzzzzzzzzzzzz_expense_approval_idempotency_closure.sql`:
the claim is read `FOR UPDATE` first (so the early return is race-safe) and an
already-approved claim returns unchanged. Authorization is preserved verbatim —
same caller-is-an-approver check, same `p_approved_by`-must-be-the-caller check,
same cross-tenant check, same `search_path` allow-list, same `SECURITY DEFINER`.

### 11.3 `get_events_in_range` carried the default PUBLIC grant

`get_events_in_range` is a tenant-scoped reader (it takes `p_business_id` and
resolves membership). Its effective ACL was
`{=X/postgres, postgres=X/postgres, service_role=X/postgres}` — the leading
`=X/postgres` is PostgreSQL's default `EXECUTE` to `PUBLIC`, so `anon` could call
it. It fails closed (`assert_business_access` raises `NOT_AUTHORIZED`), so this
was not exploitable, but an unauthenticated caller has no reason to reach a
tenant reader, and a return-type repair DROPs and recreates the function — the
exact moment a grant silently reverts to the default.

Repaired by `zzzzzzzzzzzzzzzzzzzzzzzzzz_events_range_privilege_closure.sql`
(sorts last, so the 998 blanket `GRANT` cannot override it): `PUBLIC`/`anon`
revoked, `authenticated` + `service_role` retained.

**Owner decision (2026-11-02): retained in the candidate, provisionally.**
The change stays in the local candidate for review. This is **not**
authorization to apply a privilege change to production. The reviewer must
verify the function's callers, its grants, and its behaviour under real
authenticated and service-role identities before it is applied. Nothing after
the closure file touches the function (checked by name across all later
migrations), and the replayed chain shows `anon=false, authenticated=true`;
that is local evidence, not production authorization.

### 11.4 Re-verified after the repairs

| Check | PG 15.11 | PG 17.11 |
|---|---|---|
| fresh apply, passes 1–3 | **472 / 472 / 472, 0 failed** | **472 / 472 / 472, 0 failed** |
| content hashes A/B/C | byte-identical | byte-identical |
| tables / policies / triggers / indexes A/B/C | identical | identical |
| replay-safety gate | **PASS** (543 tables, 775 functions) | **PASS** |
| tests 45–49 | PASS | PASS |
| `20_quote_portal_contract`, `04_rls_attack_suite`, `08_security_event_isolation`, `09_trigger_field_resolution`, `17_money_table_write_lockdown` | PASS | PASS |
| migration-apply gate (471 → 472) | PASS | — |

### 11.5 The one PostgreSQL 15 vs 17 difference, identified not normalised

`777` functions on PG 17 versus `775` on PG 15. The difference is exactly two
functions, both from the `ltree` extension: PG 17 ships `ltree` **1.3**, which
adds `hash_ltree(ltree)` and `hash_ltree_extended(ltree,bigint)`; PG 15 ships
**1.2**, which has neither. Nothing in the migration chain creates them. Every
schema object the chain itself defines is identical across versions.

The remaining content-hash differences are run-to-run nondeterminism
(`gen_random_uuid()` / `now()`), not version drift: two PG 15 runs differ in the
**identical** set of tables, which is what proves it is nondeterminism rather
than a version effect.
