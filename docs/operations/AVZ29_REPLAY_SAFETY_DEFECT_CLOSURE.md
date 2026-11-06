# AVZ-29 (cont.) — Replay-safety defect closure: local fix + verification

Local implementation + verification only. **No push, merge, deploy, production
write, or privilege change.** Approval gate reports APPROVAL STALE (human
re-review required); nothing here self-approves.

## Identity

| | |
|---|---|
| Base (integrated #646) | `994aa4377cadc152db95935de2f150384029c466`, tree `41c7b516299069656efc06e3ee5b658c0eadb442` |
| Fix commit | `8f41b76f7ea55a267ba55f4276ae2813ffeedeaa`, tree `484cec1796d7c2abdaa947d5f735c27227794195` |
| Worktree | `/tmp/fix646` (detached at base, then committed) |
| Owner candidate `0668bfc7` | untouched (not an ancestor, not rebased) |
| PR #646 / #656 | untouched |

Changed files (5, all SQL/JSON/test — **zero TypeScript/TSX**):

| sha256 | file |
|---|---|
| `9d657f398f935525e204f13e99a67d84aeb90593caf04040616db94d704f6611` | `supabase/migrations/055_timesheets_approval_cycle.sql` |
| `f0d7ff34fd4e581dfde88e5cc89984283b7658f8b936044e20d9f725f98e1ab0` | `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzz_anon_reachable_writer_closure.sql` |
| `b1cbf000b524af7a53972adbb6e4dfa99e25eedb81897ce3dc8482a048ce9190` | `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_account_deletion_cron_auth_rpc_closure.sql` |
| `263c5dedddfeda420a4dc1373fab41a6cfb3dd46f14893ecaf615bfbeb5ca5c2` | `tests/security/account-deletion-cron-auth.test.ts` |
| `6cecef14dce9def7d70437c444adf4265ce1b092bdb1a9f1727f52403f568540` | `scripts/replay_safety_baseline.json` |

## Three defects, all #646-lineage (proven by file ownership)

`055` is present on all candidates; the two closure files exist **only** on
`2625c535961a` (PR #646). None of the three exists on `1fb8f88` / `0668bfc7` /
`f182ea2163e6`.

### P0 — `account_deletion_cron_authorized(text)` leaks `authenticated` on replay

Measured on a fresh chain:

| | authenticated | anon | service_role |
|---|---|---|---|
| pass A | false | false | true |
| pass B (replay) | **true** | false | true |

Root cause: line 34 `REVOKE ALL ON FUNCTION ... FROM PUBLIC;` — **PUBLIC alone
does not remove a grant made directly to a role.** `998_create_all_missing_tables.sql`
grants EXECUTE to `authenticated` explicitly and sorts before the closure. The
sibling `paystack_reconcile_cron_authorized` revoke three lines below already
does it correctly (`FROM PUBLIC, anon, authenticated`).

Security impact: the RPC is a SECURITY DEFINER secret oracle comparing a
caller-supplied value against the Vault scheduler secret. Leaving it
authenticated-executable turns a 256-bit secret into an API-guessable oracle.

Fix: name the client roles. Plus negative controls for `anon` and
`authenticated`, and a positive control that `service_role` **retains** EXECUTE.

### P1 — `055_timesheets_approval_cycle.sql` aborts the second pass

```
ERROR: cannot remove parameter defaults from existing function
```

`20261023090000` re-declares `submit_timesheet(..., p_submitter_id UUID DEFAULT
NULL)` with no preceding `DROP`. `CREATE OR REPLACE` cannot remove a parameter
default, so pass B aborts. Fix: `DROP FUNCTION IF EXISTS submit_timesheet(UUID, UUID)`
before the original declaration.

### P2 — `check_api_key_usage(uuid)` gains `authenticated` on replay

| | authenticated | anon |
|---|---|---|
| pass A | false | false |
| pass B | **true** | false |

`zzzzzzzzzzzzzzzzzzzzzzzzzz_anon_reachable_writer_closure.sql` revokes **anon
only**, so the blanket-granted `authenticated` survives pass B but not pass A —
a state divergence the gate reports as `function_attribute_drift`.

Classified as **not an anon leak**: anon is denied in both passes, so the
closure's stated objective holds. Converged state is `authenticated=false`:
the function has no frontend reference, no edge call, and no migration grants it
authenticated EXECUTE. Fix: revoke it, scoped to that one function, with an
assertion so a future re-grant fails the replay.

Deliberately **not** widened to the whole `v_fns` list: `submit_timesheet` and
`mark_notification_read` carry explicit authenticated grants and are client
reachable; revoking those would be a regression.

## Verification

### Migration chain, both versions

| | PG15 | PG17 |
|---|---|---|
| pass A | 517 applied / 0 failed | 517 / 0 |
| pass B (replay) | **517 / 0** | **517 / 0** |
| fingerprint A→B | stable | stable |
| `account_deletion` after replay | auth=false, anon=false, svc=true | identical |
| `api_key_usage` after replay | auth=false, anon=false, svc=true | identical |

`account_deletion` privileges were `true/false/true` on replay **before** the
fix on both versions.

### Replay-safety gate (`scripts/check_replay_safety.py`)

| tree | verdict | findings |
|---|---|---|
| unfixed `994aa437` | FAIL | 3 — `replay_failure` (055), `function_attribute_drift` (account_deletion), `function_attribute_drift` (check_api_key_usage) |
| fixed | **PASS** | 0 |

543 tables / 800 functions compared. The gate detects the defect **twice over**:
as a loud pass-B `replay_failure` *and* independently as security-attribute
drift. Negative control: reverting the revoke to PUBLIC-only restores the
finding.

### Negative / positive controls (all fired)

| control | result |
|---|---|
| PUBLIC-only revoke → closure | `cron auth closure failed: authenticated can execute ...` |
| grant `anon` → assertion | `... anon can execute ...` |
| revoke `service_role` → assertion | `... service_role cannot execute ...` (positive control) |
| remove 055 `DROP` → replay | pass B FAIL `cannot remove parameter defaults` |
| strip P2 revoke loop, keep assertion, re-grant | `writer closure failed: authenticated can execute check_api_key_usage(uuid)` |
| P2 revoke loop applied to a re-granted function | auth true → false |
| revert closure, run security test | 1 failed / 7 → non-vacuous |

### Database suites (isolated runner, `scripts/run_db_suites.sh`)

| tree | result |
|---|---|
| fixed | 74 passed / 2 failed / 4 skipped |
| unfixed control | **74 / 2 / 4 — identical** |

Same two failures on both trees, both pre-existing and unrelated:

- `46_financial_ledger_concurrency_evidence` — a **dependent evidence-reader**
  (`from tests.ledger_evidence`); needs 45's producer in the same DB. Passes
  when run after 45 (its documented contract); the runner clones a fresh DB.
- `39_platform_ops_dashboard_rpc_access` — pre-existing.

**Method note:** an ad-hoc sequential loop over `tests/database/*.sql` reported
8 failures. That was a **false signal** — the suites are destructive and leak
state (suite 10 drops `reporting_structure`), which is exactly why the runner
isolates each suite. Only the isolated runner's result is meaningful.

### Governance

`avenize_governance.py check` with `REPLAY_SAFETY_PORT=55432`:
`supabase.replay.safety` **PASS** (was UNKNOWN — needs a live DB to be
runnable). All contract/manifest/replay/pricing/design/security gates PASS.
`types.clean` and `units.pass` FAIL only because `node_modules` was absent; with
dependencies installed, `tsc -b` is clean (rc=0) and vitest is 1691 passed /
2 failed.

### Unit tests

1691 passed / 2 failed (1693). Both failures are **pre-existing on the unfixed
integrated tree**:

- `convergenceGuards.test.ts` — `test_convergence_guards.sh` reports
  `stale fixture omits zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql`
  (37 passed / 13 failed) and `approve_convergence_plan.py --check` reports
  APPROVAL STALE. Both reproduce identically on `994aa437` with no changes.

The security test's assertion encoded the **defective** PUBLIC-only contract; it
was strengthened to the fixed contract and negative-tested.

## Achievement 3 closure — PostgreSQL 17 behavioral evidence

Beyond the chain/replay matrix above, the PG17 items were proven behaviorally,
not merely by schema inspection.

### Seed-table replay stability (PG17)

`commercial_prices = 7`, `email_templates = 3`, `integrity_rules = 1230`,
identical across pass A and pass B. (`integrity_rules` is the separate
unresolved AVZ-26 Achievement 1 item; it is stable here, not resolved.)

### `NULLS NOT DISTINCT` uniqueness — proven, not assumed

The only nulls-not-distinct index is:

```
CREATE UNIQUE INDEX commercial_prices_product_code_currency_billing_cycle_regio_key
  ON public.commercial_prices USING btree
  (product_code, currency, billing_cycle, region_code) NULLS NOT DISTINCT
```

`region_code` is nullable and is NULL on all 7 stored rows, so this index is
precisely the replay-duplication guard. Behavioral probe (inside a rolled-back
transaction, seed untouched):

```
first row inserted (region_code NULL)
RESULT: duplicate REJECTED -> NULLS NOT DISTINCT blocks replay duplication
```

Under default `NULLS DISTINCT` (pre-15 behaviour) the second row would have been
accepted and replay would have duplicated the seed row. It is rejected.

### Journal numbering under concurrency (PG17)

`distinct entry_number = total journal_entries` → TRUE. Combined with the
`NULLS NOT DISTINCT` index, both unique-key mechanisms hold on PG17.

## Outstanding

- **Approval gate is STALE by design** — my migration edits invalidate the
  sha256 pin. Re-review is a human action; not performed or self-approved here.
- `convergenceGuards` fixture staleness and the 13 guard failures are
  pre-existing on the integrated tree, not introduced by this work.
- `integrity_rules` (AVZ-26 Achievement 1) remains unresolved and is **not**
  addressed here.
- The three return-type repairs (Achievement 4) are **not** addressed here.

## Not done

No push, PR update, merge, rebase, deployment, production write, migration
application to any remote, privilege change, branch-protection change, billing
change, or paid infrastructure. AVZ-23 `253fb3fc`, PR #646 `2625c535`, and
candidate `214e7a6f` are untouched. D6 / `sarah_*` not started.

Release remains **NO-GO** pending independent review and exact-SHA CI
certification.
