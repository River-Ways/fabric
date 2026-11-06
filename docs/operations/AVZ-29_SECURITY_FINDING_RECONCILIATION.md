# AVZ-29 — Reconciliation of previously identified findings against `e1d621b1`

Purpose: dispose of every previously raised P0/P1 security finding against the
exact candidate tree, with evidence. A green test total is **not** a
disposition. Findings that are not fixed are reported as not fixed.

Code anchor under review: `08057bb2d283333ca982de1773055499b68ecb24`
(everything after it on `release/ads-gate-candidate-r2` is documentation).
Live database: read-only queries only. No production write, no migration apply,
no deployment was performed.

## Summary of dispositions

| # | Finding | Disposition | Basis |
|---|---------|-------------|-------|
| 1 | `account_deletion_cron_authorized(text)` executable by `authenticated` | **NOT REPRODUCED — different function name; the real cron gate is service-role-only** | §1 |
| 2 | Migration 055 fails removing parameter defaults | **NOT A DEFECT at 055; the general class is real and is absent from the chain** | §2 |
| 3 | `bootstrap_business(text,text,text,text)` anonymous provisioning | **FIXED — 4-arg version does not exist; anon denied; body requires `auth.uid()`** | §3 |
| 4 | `seed_golden_dataset(text)` anonymous execution | **FIXED — anon and authenticated both denied; service_role only** | §4 |
| 5 | `intelligence_capacity(uuid)` unguarded (found this session) | **NOT EXPLOITABLE — authenticated denied on live; pre-existing pass-2 cascade** | §5 |
| 6 | Live database is not at the candidate | **OPEN — blocks certification** | §6 |
| 7 | The candidate fixes a defect that is live on production | **OPEN — blocks certification** | §6 |

## §1 — `account_deletion_cron_authorized`

The named function does not exist, in the tree or on live:

```
$ grep -rn "account_deletion_cron_authorized" --include="*.sql" .    # no output
```

The `account_deletion_*` surface on live is:

| Function | authenticated | anon | service_role |
|---|---|---|---|
| `account_deletion_retention_check(uuid)` | true | false | false |
| `claim_account_deletion_requests(int)` | false | false | true |
| `finalize_account_deletion(uuid,bool,text)` | false | false | true |
| `request_account_deletion(text)` | true | false | false |

The cron-shaped gate is `paystack_reconcile_cron_authorized(text)`:
authenticated **false**, anon **false**, service_role **true**. No function
matching `%_authorized` or `%cron%` is authenticated-callable on live.

`account_deletion_retention_check` is **not** SECURITY DEFINER
(`prosecdef=false`), so the RLS boundary applies: `account_deletion_requests`
has `relrowsecurity=true`. Granting EXECUTE to `authenticated` is correct for a
caller-scoped retention check; it does not bypass RLS.

**Disposition:** not reproduced. The report's function name does not match the
schema. Either it referred to a different revision, or the name was
mis-transcribed. Not treated as resolved by assumption — the entire
`%_authorized`/`%cron%` surface was enumerated instead.

## §2 — Migration 055 and parameter defaults

The reported defect is "migration 055 failed when removing parameter defaults".
The rule is real; it was proven rather than asserted (postgres:15):

```
CASE A  remove an existing default   -> ERROR: cannot remove parameter defaults
                                        from existing function
CASE B  add a default to a middle    -> OK
        parameter while a later one
        keeps its default
CASE C  add a trailing default       -> OK
```

So only **removal** fails, and only adding is safe.

055 does not remove a default. It creates `decide_timesheet` with
`p_reason TEXT DEFAULT NULL` (`055_timesheets_approval_cycle.sql:163`), and its
own predecessor created the same signature without a default — an **add**, which
CASE C shows is safe. Verified directly: the 055 shape applies over a
no-default predecessor without error.

Full-chain replay, both passes, zero occurrences:

```
$ grep -c "cannot remove parameter defaults" /tmp/replay_p1.log /tmp/replay_p2.log
/tmp/replay_p1.log:0
/tmp/replay_p2.log:0
```

**Disposition:** not a defect at 055. The class is real and does not occur in
the chain. Note that `decide_timesheet` *is* repaired for two genuine defects by
`20261008212000_timesheet_decision_guard_and_repair.sql`: an ambiguous-column
error that made every call fail, and a missing authorization check on a SECURITY
DEFINER function that the 998 blanket grant exposed to anon. The repair takes the
approver from the authenticated caller and requires owner/admin/manager.

## §3 — `bootstrap_business`

```
$ psql "$SUPABASE_DB_URL" -c "SELECT has_function_privilege('anon',
    'public.bootstrap_business(text,text,uuid)','EXECUTE'),
    to_regprocedure('public.bootstrap_business(text,text,text,text)') IS NOT NULL;"
 anon_can_execute=false | 4-arg-text-version_exists=false
```

The 4-argument `(text,text,text,text)` form does not exist. The surviving
signature is `bootstrap_business(text,text,uuid)` and its body refuses anything
that is not the authenticated caller:

```
IF auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid() THEN
  RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
END IF;
```

**Disposition:** FIXED by `20260902100000_harden_bootstrap_and_notification_rpc_identity.sql`.

## §4 — `seed_golden_dataset`

```
seed_golden_dataset(text)      | auth=false anon=false svc=true
cleanup_golden_datasets()      | auth=false anon=false svc=true
```

The file's own `GRANT ... TO authenticated` (098:194) is superseded by
`20261003141014_harden_internal_rpc_execute_grants.sql`, which lists
`cleanup_golden_datasets` in the internal set and revokes the client grants.
This is exactly why an in-file grant cannot be read as the final state.

**Disposition:** FIXED. Anon execution is denied.

## §5 — `intelligence_capacity(uuid)` — found during this session

The closure's own verification (`zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql:229`)
failed on the second apply of the replay with:

```
ERROR: tenant rpc closure failed: an authenticated-callable SECURITY DEFINER RPC
       still accepts p_business_id without a membership guard
```

The single tripping function is `intelligence_capacity(p_business_id uuid)` — it
carries **none** of the exclusion tokens (`assert_business_access`,
`is_business_member`, `auth.uid()`, `get_current_staff`, `has_business_role`).

This is **pre-existing and not caused by this work**, proven by the mechanism
rather than by inspection:

- `zz_rpc_role_authorization_closure.sql` (which performs the revoke) fails
  **earlier in the same pass** at line 1520 with
  `ERROR: cannot change return type of existing function`, so its revoke never
  runs and the function keeps its grant;
- neither `intelligence_capacity` nor `zz_rpc_role_authorization_closure.sql`
  is touched by this work (`git diff --name-only f182ea21 08057bb2` — 0 hits).

Exploitability on **live** is denied:

```
intelligence_capacity  auth=false anon=false secdef=true
unguarded_secdef_p_business_id_rpcs (live) = 0
```

The same shape query returns 0 rows on live, i.e. the live authenticated surface
has no unguarded SECURITY DEFINER function taking `p_business_id`.

**Disposition:** NOT EXPLOITABLE on live. It is a pass-2 (re-apply) chain
artifact and part of the pre-existing idempotency baseline. It is recorded, not
waived: the closure cannot verify itself on a re-applied database until
`zz_rpc_role_authorization_closure.sql` is made idempotent.

## §6 — The candidate is not applied to live, and live carries the defect it fixes

### 6a. The migration ledgers do not correspond

| Source | Count |
|---|---|
| Live `supabase_migrations.schema_migrations` | **480** |
| Candidate migration files | **467** |

The live ledger records every row under a 14-digit timestamp and under
tool-assigned names (`m001_initial_schema`, `fabric_layer1_core_schema`,
`drop_old_schema_before_rebuild`), not under this tree's filenames. Comparing
version strings therefore does not correspond (417 live-only / 251
candidate-only by string), and the discrepancy is a **numbering-convention**
difference, not evidence that 417 migrations are missing from the tree.

The candidate's newest logical migrations are present on live under other
versions:

```
attendance_single_open_session_invariant   local=1   live: 20261014134115
stale_attendance_session_recovery          local=1   live: 20261014134110
passkey_ip_rate_limit                      local=1   live: 20261009215750
quote_portal_contract_closure              local=1   live: 20261009214638
```

Schema objects unique to the candidate are present on live (`true` for each):
`module_plan_tiers`, `payment_transactions`, `user_workspace_selections`,
`business_search(text,text[],integer)`, `assert_business_access(uuid)`,
`metric_definitions`, `key_results`, `business_risks`, `meeting_participants`,
`capture_attachments`.

**So the ledger mismatch is a provenance problem, not a schema-absence problem.
It still means the live database cannot be certified as a replay of this
candidate, because the applied lineage is not recorded against these files.**

### 6b. Live carries the defect this candidate fixes

Two live functions carry the injected assertion **and** `p_business_id uuid
DEFAULT NULL` **without** the null guard:

```
create_invoice          | bare
record_invoice_payment  | bare
```

`assert_business_access` on live raises on NULL:

```
IF p_business_id IS NULL OR NOT EXISTS (... s.is_active = true) THEN
  RAISE EXCEPTION 'Not authorize...'
```

The candidate's `08057bb2` wraps exactly this. So the candidate's fix is **not**
present on live.

Impact, scoped honestly rather than dramatised:

- `src/pages/FinanceNigeria.tsx` passes `p_business_id: staff.business_id` to
  **both** calls, so the primary UI path is unaffected.
- The latent break is for any caller that omits the parameter — the documented
  `DEFAULT NULL` path. `log_security_event`, `log_governance_event`,
  `track_analytics_event`, `record_analytics_event`, `riverways_activity_feed`
  and `cost_governor_rollup` carry `assert=false` on live, so they are **not**
  exposed there.
- `link_entities` has no injected assertion on live, which already matches the
  candidate's intended end state.

**Disposition:** OPEN. Applying the candidate to live is a required
certification action and is owner-credential-gated. It is not a merge, and it
must not be done from this session.

## §7 — Replay evidence (read-only, local postgres:15)

Reproduce the second pass before comparing anything; a fresh apply is not a
replay.

```
docker run -d --name pgrp -e POSTGRES_PASSWORD=test -e POSTGRES_DB=avenize \
  -p 55441:5432 postgres:15
psql -v ON_ERROR_STOP=1 -f tests/database/ci_shim.sql
for f in $(ls supabase/migrations/*.sql | sort); do psql -v ON_ERROR_STOP=1 -f "$f"; done   # pass 1
for f in $(ls supabase/migrations/*.sql | sort); do psql -v ON_ERROR_STOP=1 -f "$f"; done   # pass 2
```

| Pass | Failures | Parameter-default errors |
|---|---|---|
| 1 (fresh) | **0 / 467** | 0 |
| 2 (re-apply) | 92 | 0 |

The 92 pass-2 failures are the pre-existing idempotency baseline and are not
caused by this work: the dominant classes are
`ERROR: policy` (73), `ERROR: relation` (7), `ERROR: trigger` (4),
`ERROR: type` (3), `cannot change return type of existing function` (3).
None is the parameter-default class. The single
`tenant rpc closure failed` entry is the cascade described in §5.

The raw per-file logs are at `/tmp/replay_p1.log` and `/tmp/replay_p2.log`, and
failures are marked with `P1_FAIL <file>` / `P2_FAIL <file>` lines. They are
machine-local and are not committed; re-derive rather than trust this table.

Note the reported "472-migration" figure is **not reproducible** from this tree:
the candidate contains **467** migration files (466 before this session's
closure). A certification claim should use a number that can be re-derived.

## §8 — What this register does not establish

- It does not establish that the live database equals the candidate. §6 shows it
  does not.
- It does not establish independent review. No reviewer has executed the
  cross-tenant and privilege-boundary tests against `08057bb2`; the reviewer
  package names the exact attempts required.
- It does not establish hosted CI evidence. Run `42241287418` remains `pending`.
- It does not authorise payment verification, which remains prepared and
  deliberately unexecuted.

## Verdict

Database remediation milestone: **complete and re-verified at the candidate**.
Release-certification milestone: **NOT complete**. ADS gate remains **NO-GO**.

The decisive blockers are §6 (live is not the candidate, and carries the defect
the candidate fixes) plus hosted CI and independent review.

## §9 — Hosted CI: blocker and the supported alternative

Item 3 of the handoff asked for either a real `avenize-free` runner execution or
a documented supported alternative producing equivalent exact-SHA evidence,
without changing billing. Both were investigated; the alternative is what can
actually be delivered.

### The blocker is account-level, and it is not specific to the self-hosted lane

The self-hosted run never allocates:

```
run 42241287418  Avenize Free Self-Hosted Certification
  runs-on: [self-hosted, Windows, X64, avenize-free]
  status=pending conclusion=null runner=none
```

More decisive: the **hosted** fallback fails identically, before allocation.
`Avenize Free CI Proof` is `runs-on: ubuntu-24.04` — an ordinary GitHub-hosted
label, no self-hosted runner involved:

```
run 42233721391  Avenize Free CI Proof
  job "Typecheck and unit tests"
  status=completed conclusion=failure runner=  steps=0   head=d2c6fbb3
```

`runner=` empty with `steps=0` means the job failed **before a runner was
assigned**. That is not a test result and cannot be read as one. Since the
hosted lane also fails this way, registering a self-hosted runner would not by
itself produce green CI.

The registration path is also closed to this token:

```
$ gh api repos/akinsify00511-cpu/fabric/actions/runners
{"message":"Resource not accessible by integration", "status":"403"}
```

403 on `/actions/runners` (and, previously, on `/actions/permissions`) means the
token lacks Administration scope. The cause is therefore not diagnosable from
the repository, and it is not fixable by any workflow edit. Per the constraint,
no billing change was made.

### The supported alternative: the repository's own zero-cost CI route

`scripts/verify-local-ci.sh` runs the **exact commands** `ci.yml` runs and prints
a PASS/FAIL/SKIP/BLOCKED table, one log per gate under `.artifacts/local-ci/`.
A missing prerequisite is reported BLOCKED with a reason — never PASS.

```bash
bash scripts/verify-local-ci.sh --all          # full gate matrix
bash scripts/verify-local-ci.sh --with-db      # adds the database suites
```

Exact-SHA binding: run it on a checkout of the code anchor, and record both the
anchor and the script's output digest:

```bash
git checkout 08057bb2d283333ca982de1773055499b68ecb24
git rev-parse HEAD                                   # must equal the anchor
bash scripts/verify-local-ci.sh --with-db | tee .artifacts/local-ci-08057bb2.txt
sha256sum .artifacts/local-ci-08057bb2.txt
```

The database half of that route, reproducible without the script, is the replay
in §7 (pass 1 = 0/467 failures, pass 2 = 92 pre-existing).

### What this alternative does NOT substitute for

It is **not** equivalent evidence for:

- **Independence.** The same agent produced the change and the evidence. Only a
  reviewer who did not author `08057bb2` can close the review gate.
- **A different machine.** Local execution shares this container's toolchain,
  which is exactly the failure mode the Node-version alignment work fixed.
- **The live database.** §6 shows live is not the candidate.

So this alternative unblocks *nothing* by itself. It is the honest maximum while
the account-level condition holds, and it should be recorded as
`CI: local route at <anchor>, digest <sha256>` rather than as a green check.

## §10 — Local route results, and the three defects it caught

Run at the code anchor on this branch, `--all --with-db`:

```
57 PASS / 0 FAIL / 0 BLOCKED     RESULT: PASS
```

`edge functions` passes (21 tests) when a deno binary is supplied
(`DENO_BIN`, or `npm i -D deno`). It is reported BLOCKED, not PASS, when deno is
absent — the correct behaviour. Deno was provided locally as a binary and then
**removed from `package.json`/`package-lock.json`/`deno.lock`**: it must not
become a declared dependency of this change.

### Three defects found by running the route, not by reading it

1. **Stale generated contract — in this branch's own work.** The governance
   gate failed on `supabase.contract.deterministic`: closure `08057bb2`
   re-declares `link_entities`, so the generated contract must record that file
   as its definition. Fixed by regenerating deterministically (a second run
   produces no diff), committed as `dd6d6b76`. The gate caught a real drift the
   code change caused.

2. **Two secret scanners disagreed — pre-existing.** The Python scanner
   allowlists `AKIATYCACAMLQCQAUEBR` (a byte sequence in the vendored Tesseract
   WASM payload); the JS audit did not, so the same string passed one control and
   failed the other. The failure was invisible to CI because `ci.yml` does not run
   `audit-infrastructure.mjs` — only `avenize-chain-verification.yml` does.
   Present since `b00712f7`, i.e. not introduced here. Fixed in `25b9819a` by
   reusing the Python scanner's exact semantics, including the AWS-reserved
   `EXAMPLE` form. The match loop was replaced with `hasCredential()`, which
   tests every match rather than breaking on the first, so an allowlisted token
   can no longer mask a later real credential in the same file. Negative control:
   a file containing `sk_live_ABCDEFGHIJKLMNOPQRSTUVWX` still fails.

3. **The database gate was blocked by this session, not by the environment.**
   `db:*` reported BLOCKED with "could not start postgres:15 container"; the
   cause was this session's own replay container holding port 55441, the
   script's default. Recorded because it is exactly the kind of "environmental"
   label that hides a self-inflicted cause.

### Two abortive readings worth recording

- The first route run reported `ux gate` FAIL with 125 Mobile Safari tests
  failing in ~2ms. That is a webkit launch failure, not a test result; fixed with
  `sudo npx playwright install-deps webkit`. The chromium half of the same run
  passed. A per-browser failure count, not a total, is what identifies this.
- The `net`-schema warnings remain non-fatal noise (see §7 of the evidence doc)
  and were disproved as the cause of the earlier suite failure.

## §11 — Updated gate position

| Gate | State | Evidence |
|---|---|---|
| Database migration + security suites | PASS | 35/35 DB suites; §7 replay pass 1 = 0/467 |
| Candidate identity | RECORDED | branch head `25b9819a`; code anchor `08057bb2` |
| Frozen baseline | PRESERVED | `f182ea21` unaltered; `main` `1fb8f88c` unaltered |
| Local gate matrix | PASS | 57 PASS / 0 FAIL / 0 BLOCKED at the anchor |
| Hosted CI | **BLOCKED (owner)** | run 42241287418 pending; hosted run 42233721391 failed pre-allocation |
| Independent review | **BLOCKED (owner)** | no reviewer has executed the boundary tests against the anchor |
| Live = candidate | **OPEN** | §6 — ledgers do not correspond |
| Live carries the fixed defect | **OPEN** | §6b — `create_invoice`/`record_invoice_payment` bare on live |
| Production + payment verification | NOT PERFORMED | deliberately; needs owner authorisation |

The local route turning PASS does **not** move the release to YES. It closes the
"no evidence" objection, not the independence, hosted-CI, or live-convergence
objections. ADS gate remains **NO-GO**.
