# Ads Gate Closeout — 2026-11-09

Release candidate: branch `fix/convergence-required-migrations`, PR #685.
**HEAD `7c1534e4664c9b21b8d27ead5563caea15bb585f`, tree `82512c13ffdc9445c196fd16ddade36dd22a4b8a` — the battery below ran on this exact commit.**

Base: `origin/main` = `f058729da6e6ea8b010dc10d445b887e123dc591`
(tree `ba1a710bb08a93023801343d4499a2c8db7d9785`). Merge base = `f058729…`;
candidate is **24 ahead / 0 behind** — an isolated, additive candidate.

## 1. Runner allocation — allocation-proof evidence

Evidence is `runner_id`, not the run conclusion: a job that fails before a runner
is assigned reports `failure` exactly like a job that ran and failed. Every
sampled job across 12 different workflows on this HEAD:

    runner_id=0   steps=0   runner_name=""   (failure)

including the newly added jobs (`convergence-safety`, `Semgrep source security
scan`, `Dependency and repository hygiene`) and the pre-existing ones
(`Fresh database migration chain`, `Gitleaks secret scan`, `OpenSSF Scorecard`,
`android`, `ios`, …). Failure occurs **before runner allocation**.

The self-hosted lane `[self-hosted, Windows, X64, avenize-free]`
(`.github/workflows/free-self-hosted-certification.yml`) was dispatched and
**queued for minutes with `runner_id=0`** — i.e. no self-hosted runner is
registered or online for this repository. There is no free self-hosted runner to
recover; nothing on the repository side can allocate one.

`/repos/…/actions/permissions`, `/repos/…/actions/runners` and
`/users/…/settings/billing/actions` all return **403 Resource not accessible by
integration** to the available token (valid token, insufficient scope), so the
account-level cause cannot be confirmed from here.

**Conclusion:** account-level Actions state. Not a repository defect, not
fixable from the codebase. Owner action: Settings → Billing → confirm the
Actions spending limit/quota, or register the documented self-hosted runner.

## 2. Executed locally on the exact candidate SHA

`scripts/verify-local-ci.sh --all` runs the same commands as CI.

| Battery | Result |
|---|---|
| `verify-local-ci.sh --all` (PG15) | **62 PASS / 0 FAIL / 0 BLOCKED** |
| `verify-local-ci.sh --with-db` (`PG_IMAGE=postgres:17`) | **61 PASS / 0 FAIL / 0 BLOCKED** |
| `test_convergence_guards.sh` | **35/35** |
| `verify_redteam_closure.py` | 18/18 guarded, exit 0 |
| `validate_convergence_plan.py` | exit 0 |
| vitest `convergenceRequiredMigrations` | **6/6** |
| `security:all` (10 audits) + asal5 + secret-scan | PASS |
| `npm audit --audit-level=high --omit=dev` | PASS |
| `verify:cloudflare-config` | **31/31** |
| `wrangler deploy --dry-run` | OK — 320 assets, no deploy |

Included in both batteries: `migrations apply` and 35–36 DB suites —
`04_rls_attack_suite`, `17_money_table_write_lockdown`,
`18_auth_rate_limit_rpc_lockdown`, `19_public_legacy_rpc_lockdown`,
`30_export_authorization`, `31_staff_directory_privacy`,
`32_tenant_rpc_authorization`, `33_unprotected_table_rls`,
`34_rls_policy_closure`, `45_public_booking_surface_lockdown`,
`46_resource_ownership_authorization` (the C2 closure test), and the rest — plus
the Playwright UX gate (chromium + Mobile Safari) in the `--all` run.

The PG17 matrix is a full second pass of the DB battery on
`postgres:17` (image confirmed via `docker ps`), not a subset.

## 3. Red-team scope and confirmed fixes

The `avenize-security-redteam` skill was reviewed and is on the branch. PR #682's
`security-battery.yml` **failed the repository's own workflow-safety gate**: its
Nuclei install piped an installer from a mutable branch ref into a shell
(`curl … raw.githubusercontent.com/projectdiscovery/nuclei/main/install.sh | bash`).
Fixed by downloading the pinned v3.11.1 release asset and verifying its sha256
against the official checksums file. Every third-party action is pinned to a full
commit SHA. Live active scans remain manual-only, restricted to the
`avenize.com` / `app.avenize.com` allowlist.

Closure verifier hardened over five review rounds (each round found the previous
one's gap):

1. empty-set bypass and comment-only guard;
2. last-function body bleed;
3. block comments, string literals, bare `auth.uid() IS NULL`;
4. dollar-quoted literals, identifier-substring matches;
5. omitted RPC, nested block comments, `E'…'` strings, duplicate redefinition.

## 4. Residual risks (documented, not silently closed)

- `REQUIRED_SECURITY_MIGRATIONS` in `scripts/convergence_requirements.py` is an
  ordinary editable module. Removing C2's entry and regenerating the approved
  snapshot would omit it. Mitigated by the approved snapshot pinning the closure
  file's exact sha256 (exit 8 on any edit) and by the list being a small,
  diff-visible file. A name-based cross-check was written and reverted — 22
  closure migrations ship and only 2 are drift-invisible, so it false-positived.
  The correct fix is a per-migration classification marker (future work).
- The verifier is static and cannot judge reachability (a guard after an
  unconditional `RETURN`, or inside `IF FALSE THEN`). The apply path covers this:
  the approved snapshot pins the reviewed bytes, so the reviewed artifact is the
  one applied.
- CI cannot produce evidence while runners are unallocated (section 1).

## 5. Not done (requires explicit authorization)

No merge, no production migration, no deploy, no DNS/route change, no billing
change, no production write. Payment verification in a provider sandbox was not
performed — it is last and needs an authorized sandbox transaction.

## 6. Ads Gate decision

**NO-GO**, with all code-side blockers closed.

Reason: every gate that can be executed has evidence and passes on the exact
candidate SHA, but two required gates cannot be evidenced here — CI runner
allocation (account-level) and independent review (in progress at time of
writing). The candidate is deployable; the release decision is blocked on
evidence that this environment cannot produce, not on a code defect.

## 7. Independent review history (rounds 6-8; round 9 blocked)

Every round was a fresh-context reviewer conversation, not the author. Each
found a real gap the previous round missed:

| Round | Found | Fixed |
|---|---|---|
| 6 | decoy guard `p_claim_id IS DISTINCT FROM auth.uid()` — matches a param-vs-caller pattern but binds a claim id | tightened `SELF_SCOPE` to a parameter bound to the caller; extended suite 46 to all 18 RPCs |
| 7 | suite 46 called `deny_time_off` with `gen_random_uuid()` — a non-existent id, so the not-found branch fired and the assertion passed with the guard deleted. A real cross-tenant write LANDED | seeded REAL tenant-B `time_off_requests` + `notifications` rows; assertion now targets them |
| 8 | `unlock_achievement` used a random achievement id (FK masked it); `submit_timesheet` masked by a nested guard | real `achievements` fixture; documented the nested-guard case |

Round 9 (final confirmation) is **BLOCKED**: the environment's daily sandbox
quota (20/day) is exhausted, so no further reviewer conversation can start. It
is not run and not faked.

Verified after each fix on a disposable postgres:15: pristine suite 46 exit 0
(22 assertions); removing a guard -> exit 3 with the exact failing assertion.

## 8. Ads Gate decision (final)

**NO-GO**, with all code-side blockers closed.

Everything executable passes on the exact candidate SHA (PG15 62/62, PG17 61/61,
harness 37/37, all security audits, Cloudflare 31/31, three full independent
review rounds with every finding fixed). The gate is not YES because two
required gates have no evidence this environment can produce:

1. **CI runner allocation** — account-level; every job fails before a runner is
   assigned (`runner_id=0`). Owner action.
2. **Final independent review (round 9)** — blocked by the daily sandbox quota.

Neither is a code defect. The candidate is deployable; the release decision
awaits evidence that is not producible here.

## 17. Evidence-scope statement (qualification A)

The battery was re-run after the round-9 guard-removal work so the evidence
applies to the CURRENT candidate HEAD, not an earlier code SHA:

| Ref | Commit | Tree | Battery |
|---|---|---|---|
| Candidate HEAD (= code SHA) | `7c1534e4664c9b21b8d27ead5563caea15bb585f` | `82512c13ffdc9445c196fd16ddade36dd22a4b8a` | PG15 **63 PASS / 0 FAIL / 0 BLOCKED** |
| Earlier code SHA (superseded) | `52babd9...` | `ae3d53d...` | PG15 62/62, PG17 61/61 |
| Base `origin/main` | `f058729d...` | `ba1a710b...` | - |

Any later commit on this branch MUST be docs-only, or the battery must be re-run.
**This report is supplied evidence produced by the author; it has not been
independently reproduced by a separate party.** The three independent review
rounds were separate reviewer conversations, but they reviewed an earlier SHA;
the round-9 confirmation is BLOCKED (environment daily sandbox quota exhausted,
twice).

## 18. Remaining release sequence (owner)

| # | Action | Completion evidence |
|---|---|---|
| 1 | Preserve candidate + evidence | HEAD/tree/base + migration sha256 `ec32f6a8...b6eb` |
| 2 | Restore GitHub Actions runner allocation | successful workflow execution on `7c1534e` |
| 3 | Final independent review | written verdict against `7c1534e` + tree |
| 4 | Payment sandbox verification | synthetic transactions + reconciliation (provider test mode only) |
| 5 | Owner release decision | explicit GO |

No production migration, deploy, merge, or payment operation is authorized by
this report.

## 19. Blocker-resolution pass (2026-11-09) — both blockers are owner-scope

Executed the two certification blockers directly; neither is resolvable from this
environment. No engineering work was reopened.

**Blocker 1 — GitHub Actions runner allocation.** Re-probed with fresh evidence.
Every job of every recent workflow fails BEFORE runner allocation:
`runner_id=0`, `runner_name=""`, `steps=0`. Reproduced across 8 runs / 11 jobs,
including CodeQL, Gitleaks, TruffleHog, npm dependency audit, OpenSSF Scorecard,
Dependency Review, and Brand Constitution. The account-level cause is not
readable or fixable from here: the repository token gets **HTTP 403
"Resource not accessible by integration"** on
`GET /repos/{r}/actions/permissions`, `GET /repos/{r}/actions/runners`, and
`POST /repos/{r}/actions/runners/registration-token` — so a self-hosted runner
cannot be registered and Actions policy cannot be changed. Owner action:
Settings -> Actions -> confirm runners are enabled and the included-minutes
quota is not exhausted; or register a self-hosted runner.

**Blocker 2 — round-9 independent review.** Retried three times; each attempt
fails at task start with the environment's daily sandbox limit (20). The review
conversation cannot be created, so round 9 remains BLOCKED and is not faked.
Owner action: raise the sandbox quota, or run the review from a separate
environment using `/tmp/review9.txt` (the exact prompt is preserved in this
branch's PR description and reproduced below).

**Round-9 review prompt (verbatim, for an independent reviewer):** see the PR
#685 description. It verifies the 37/37 harness, the 18/18 closure verifier,
the validator, the migration sha256, and — the new item — the RPC guard-removal
harness's masking scenarios (`submit_timesheet`, `unlock_achievement`, control
`deny_time_off`).

Nothing else changed: code SHA `7c1534e`, branch tip `b614caf` (docs-only after
it), migration byte-identical.

## 20. Owner-dependent release tasks (backlog)

Two release blockers are explicitly **owner-dependent infrastructure tasks, not
code defects**. Neither is complete until evidence exists; neither should be
misclassified as an engineering defect.

| ID | Task | Owner action | Completion evidence | Status |
|---|---|---|---|---|
| REL-01 | Restore GitHub Actions runner allocation and produce exact-SHA CI evidence | GitHub account/repo admin: Settings -> Actions -> confirm runners enabled and included-minutes quota not exhausted; or register a self-hosted runner. The current token cannot do this (403 on `/actions/permissions`, `/actions/runners`, `/actions/runners/registration-token`). | A successful workflow run against the candidate code SHA `7c1534e` (all jobs `runner_id != 0`, `steps > 0`) | BLOCKED (owner) |
| REL-02 | Complete independent round-9 certification | Provide a separate reviewer environment, or raise the environment's daily sandbox quota (20). Reviewer must run the round-9 prompt against the candidate and its evidence. | Written round-9 verdict against `7c1534e` + tree, from a reviewer other than the author | BLOCKED (owner) |

Evidence for the REL-01 blocker (re-measured 2026-11-09): every job of every
recent workflow failed before runner allocation — `runner_id=0`,
`runner_name=""`, `steps=0` — across CodeQL, Gitleaks, TruffleHog, npm dependency
audit, OpenSSF Scorecard, Dependency Review, and Brand Constitution. Failure
occurs before runner allocation, so a red check is not a test result.

Evidence for the REL-02 blocker: the review conversation cannot be created; task
start returns "Daily sandbox limit of 20 reached" (retried three times).

These tasks do not block unrelated product workstreams (e.g. the redesign), which
progress independently on their own branches.


## REL-01 re-measured (2026-11-10) — runner allocation, allocation-proof evidence

Measured with `runner_id` (the only field that proves allocation), not run
conclusions:

| Lane | Run | Job evidence | Verdict |
|---|---|---|---|
| Hosted (`ubuntu-latest`) | runner-probe 42776578352 | `runner_name=""`, `runner_id=0`, `steps=0` | failure **before** allocation |
| Self-hosted (`[self-hosted, Windows, X64, avenize-free]`) | free-self-hosted-certification 42776630345 | `status=queued`, `runner_id=0`, `steps=0` for >2 min | **no runner picking it up** |
| Every workflow on the current SHA | e.g. 42776486653 | `runner_id=0`, `steps=0` | failure before allocation |

Conclusion: the account-level hosted allocation is still exhausted, **and the
documented free self-hosted Windows runner is not currently registered/online**
(the lane queues indefinitely). Neither is fixable from the repository.

Owner action (either restores CI without paid minutes):
1. Bring the `avenize-free` self-hosted runner machine online and confirm it is
   registered to `akinsify00511-cpu/fabric` with labels
   `self-hosted, Windows, X64, avenize-free`; **or**
2. Confirm Settings → Billing and plans → Actions spending limit is not $0
   (hosted allowance resets at the start of the next billing cycle).

Until then, the local battery is the evidence of record. Runner listing and
billing endpoints both return HTTP 403 to the repository token, so the account
state itself cannot be read from a session.


## Local battery re-run on `b1f2490` (2026-11-10)

`bash scripts/verify-local-ci.sh --with-db` -> **RESULT: PASS — every executed
gate passed** (exit 0). Tally: **62 PASS / 0 FAIL / 0 BLOCKED**.

- Migrations: **Applied 468/468 cleanly** on a fresh postgres:15 baseline
  (`.artifacts/local-ci/db-migrations.log`).
- DB / RLS / authorization suites, typecheck, lint, unit, build, security:all,
  design + UI + brand + anti-slop constitutions, schema drift, session
  lifecycle, localization, governance, edge functions — all PASS.
- The working tree is clean after the full run: the convergence guard harness
  no longer mutates the real red-team migration (fixed in `b1f2490`).

This is the evidence of record while GitHub-hosted runner allocation stays
exhausted (REL-01).


## Definitive battery on final SHA `85b4735` (2026-11-10)

`bash scripts/verify-local-ci.sh --all` -> **RESULT: PASS — every executed gate
passed** (exit 0). Tally: **63 PASS / 0 FAIL / 0 BLOCKED**.

| Gate group | Result |
|---|---|
| Migrations (fresh postgres:15) | **468/468 applied cleanly** |
| Unit tests | **1378/1378** (148 files) |
| UX (chromium + Mobile Safari) | **66 passed** |
| typecheck, lint, build, security:all, schema drift, session lifecycle, design/UI/brand/anti-slop constitutions, localization, governance, edge functions | PASS |

The working tree is clean after the full run (the convergence guard harness no
longer mutates the real red-team migration — `b1f2490`).

Environment note: the first `--all` run failed only the UX gate on Mobile
Safari with "Host system is missing dependencies to run browsers". That is an
environment gap, not a code failure — installing `playwright install-deps
webkit` made the same gate pass with 66 tests. Chromium had passed throughout.


## Candidate freeze + PR #682 incorporation (2026-11-10)

**Security candidate:** branch `fix/convergence-required-migrations`,
SHA `4ac0278` (tree `4516f57`), local == remote, `origin/main` is an ancestor
(no rewrite, main untouched at `f058729`).

Work shipped on the candidate this session:

1. **Live grant-surface audit** (`32187b8`) — 324 client-callable SECURITY
   DEFINER functions: 300 guarded, 24 public by design, **0 unguarded
   tenant-data functions**.
2. **Convergence guard-harness fix** (`b1f2490`) — the harness mutated a real
   tracked security migration in place; it now works on a throwaway copy. This
   is a confirmed defect: the harness could leave a commented-out
   `assert_business_access` guard in the repository, and it failed its own
   suite (4 failures) on an otherwise clean checkout.
3. **PR #682 incorporation** (`85b4735`) — the `avenize-security-redteam` skill
   and two security workflows, with the Nuclei install pinned (the PR's
   `curl …/main/install.sh | bash` was an unpinned pipe-to-shell). Additive;
   no existing gate modified.

**Evidence of record** (GitHub-hosted runner allocation still exhausted, REL-01):
`verify-local-ci.sh --all` -> 63 PASS / 0 FAIL / 0 BLOCKED; 468/468 migrations;
1378 unit; 66 UX; Cloudflare build 48/48.

**Not done (blocked, not faked):** independent review (no second reviewer
available), payment sandbox verification (needs owner authorization).


## Evidence boundary — what the battery proves (exact identities)

Two identities must stay distinct; the battery was executed against the first.

| Identity | SHA | Tree SHA | Role |
|---|---|---|---|
| Battery point | `85b4735` | `f7776bdc` | the commit `verify-local-ci.sh --all` ran against |
| Final candidate tip | `2227909` | `4540f358` | tip at freeze |

Exact diff `85b4735..2227909` (`git diff --name-status`):

    M  docs/operations/ADS_GATE_CLOSEOUT_2026-11-09.md

blob `ed209a87` -> `b472cf98`. Exactly one file changed, and it is
documentation. No executable, workflow, migration, script, configuration or
dependency file changed — `git diff --name-only 85b4735 2227909 | grep -v '^docs/'`
is empty. `85b4735` is a linear ancestor of `2227909` (no rewrite, no merge).

The battery results therefore transfer to `2227909` by exact diff and tree
comparison, not by assertion. Rule: the battery applies to any commit that
differs from `85b4735` only under `docs/`. Any later commit that changes code,
workflow, migration, script or config invalidates it and requires a re-run.

Four claims that prove different things — never collapse them:

1. **Local CI** — `verify-local-ci.sh --all` = 63 PASS / 0 FAIL / 0 BLOCKED.
   Executed in this workspace against `85b4735` (+ docs-only deltas).
2. **GitHub CI** — `runner_id=0`, `steps=0`. NOT executed; runner allocation
   exhausted (REL-01). A red check here is infrastructure, not a test result.
3. **Independent review** — NOT obtained. No second qualified reviewer.
4. **Production authorization** — NOT granted. No merge, deploy, migration,
   DNS/route change, billing change or live payment.
