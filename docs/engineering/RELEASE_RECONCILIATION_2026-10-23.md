# Release reconciliation — 2026-10-23

Reconciling the local tree, PR #601, and the live production deployment before
any release decision. Every claim below is backed by a command whose output is
reproduced here.

## 1. Commit reconciliation — RESOLVED

| Ref | SHA | Migrations | Status |
|---|---|---|---|
| `origin/main` | `19ab766` | 470 | deployed to production |
| PR #601 head | `25b2a503` | 470 | open, draft; **ancestor of local HEAD** |
| Local branch head | `c255ea5` | 476 | 13 commits ahead of the PR head |

`git merge-base --is-ancestor 25b2a503 c255ea5` → **yes**. The PR head is an
**ancestor** of the local branch, so nothing on the PR is missing locally and
there is no divergence to reconcile. The 13 local commits are the newer
security/time-tracking/notification work; they are unpushed **only because the
token expired**, not because of a conflicting edit.

The 13 local commits, in order:

    c255ea5 docs(agents): record the notification P0 and the final 67/0/0 baseline
    917cc53 fix(notifications): resolve send_notification business_id from the recipient
    12d0da9 docs(agents): record the 2026-10-23 time-tracking P0 and residual-writer closure
    523e4b9 fix(security,time): close residual cross-user writers and repair both time-entry write paths
    4240bba docs(agents): record the 2026-10-23 Gauzy-benchmark session
    3e3df7d docs(engineering): correct the closeout against the sources it cites
    265630d fix(security): drop the misplaced service_role assertion; stop the route hiding a missing driver
    642a6cf chore(contract): regenerate the manifest for the timesheet closure objects
    20c2af2 fix(security): stop the anon closure from re-granting service_role in bulk
    df57f27 fix(security): close five anon-reachable unguarded writers
    93c129a test(ci): register the timesheet lock closure suite in the local CI list
    8f1457e refactor(timesheet): consolidate the locked-week guard and document the correction boundary
    cfd44e4 fix(timesheet): close three lock bypasses found in independent review

## 2. Production discrepancy — RESOLVED

The Cloudflare comment on PR #601 reports a **preview** deployment.
`cloudflare-preview.yml` triggers on `pull_request`; `cloudflare-production.yml`
triggers only on `workflow_dispatch` (manual promotion). A preview is not
production.

Identified production's exact commit by building each candidate with the real
production environment (`VITE_SUPABASE_URL` + the publishable key extracted
from the live bundle) and comparing the content-hashed entry chunk:

| Built ref | Entry bundle |
|---|---|
| `origin/main` `19ab766` | `index-CEYPXjZy.js` ← **matches production** |
| PR #601 `25b2a503` | `index-rSwRu3SG.js` |
| local `c255ea5` | `index-D5NUXAnx.js` |
| **served by app.avenize.com** | **`index-CEYPXjZy.js`** |

Rebuilding `main` a second time reproduced `index-CEYPXjZy.js` exactly, so the
match is not coincidence. **Production is running `main` (`19ab766`) and has
not received the PR branch or the local commits.**

Live probes (read-only, no writes, no deploys):

    https://avenize.com/         200  CSP + HSTS present, server: cloudflare
    https://app.avenize.com/     307  -> https://app.avenize.com/app
    https://avenize.com/robots.txt  200

The Cloudflare managed challenge documented in earlier sessions is **gone** —
public routes answer normally.

## 3. CI failure diagnosis — RESOLVED, and the first reading was WRONG

The recorded PR-head run shows many red checks. Reproducing on the exact commit
`25b2a503`:

    typecheck                PASS
    schema-drift             PASS
    check_rpc_authorization  PASS
    migrations               PASS  470/470 clean on fresh PostgreSQL 17
    unit tests               PASS  1372/1372

A local run of the full gate matrix initially reported **61 PASS / 1 FAIL**
(`unit tests`). That failure was **my own environment, not the code**:

`verify_production_contract.py` reads `SUPABASE_URL` **or** `VITE_SUPABASE_URL`
(line 207). I had `export`ed `VITE_SUPABASE_URL` earlier in the session to build
with a production-matched environment. The unit suite shells out to
`scripts/test_verifier_negatives.sh`, which points the verifiers at a local
fixture server via `SUPABASE_URL` — but the child process still inherited
`VITE_SUPABASE_URL`, so `verify_production_contract.py` fell back to it and
probed the **real** Supabase host. The 180-second test timeout then fired.

Measured both ways on the same commit:

    with VITE_SUPABASE_URL exported :  hang, timeout after 180s
    env -u VITE_SUPABASE_URL ...    :  PASS in 0.96s, 8/8 negative checks

Clean environment, PR head: **1372/1372 pass**. Clean environment, local HEAD:
**1372/1372 pass, exit 0**.

### The real defect this exposed (in the test, not the product)

The negative suite proves the verifiers fail closed, but it is **not isolated
from ambient Supabase configuration**. `test_verifier_negatives.sh` sets
`SUPABASE_URL` for each child yet leaves `VITE_SUPABASE_URL` and
`SUPABASE_KEY` inheritable, so any caller that has those exported silently
redirects the "offline fixture" probes at a live host. In CI that is benign
(the variables are unset), which is why the gate is green there — but it makes
the suite environment-dependent and can hang a developer machine for 3+ minutes.

**This is a test-harness isolation bug, not a product defect, and it is
pre-existing**: the identical hang reproduces on clean `origin/main`.

### Fixed

`scripts/test_verifier_negatives.sh` now clears the whole Supabase variable
family before running any probe. Proof, same machine, same commit:

    with VITE_SUPABASE_URL + VITE_SUPABASE_ANON_KEY + SUPABASE_DB_URL exported
      before : hang, killed at 200s
      after  : PASS in 1.0s, 8/8 negative checks

The negative controls still fire: breaking `verify_live_db.sh` yields
`passed: 6 | failed: 2`, and restoring it returns `passed: 8 | failed: 0`. A
guard that stops failing when the control breaks would be worse than the bug.

Full gate matrix after the fix, with the production env deliberately exported:
**67 PASS / 0 FAIL, exit 0** — so the suite is no longer environment-dependent.

## 4. What is genuinely NOT resolved

- **The remote CI red is unverified, not disproven.** `GITHUB_TOKEN` returns
  **401** (checked repeatedly; the repo is private so the public API returns
  404). Job logs were previously `BlobNotFound`. The most probable cause remains
  the documented account-level runner-allocation outage — every job in the
  recorded run failed with `runner=''`, `steps=0`, which is failure **before**
  runner allocation, and `build`/E2E were **skipped** rather than failed, which
  is the signature of a job whose `needs:` never ran. But this is inference from
  the run *shape*, not from logs. It is **not** claimed as proof.
- **The four migrations are NOT applied to production.** Production is `main`
  `19ab766`; the local work is 476 migrations. Applying them needs
  `SUPABASE_DB_URL` and explicit authorization.
- **PR #601 was not updated.** 13 commits are local only.

## 5. Decision

**NO-GO for paid ads.** Local green does not override a red remote, an
unverified CI cause, and unapplied production migrations. Production stays on
`main` `19ab766`, which is serving correctly and is not disturbed by this work.

### Blocker requiring owner action

A valid `GITHUB_TOKEN` (or `SUPABASE_ACCESS_TOKEN`) to push the 13 commits and
read the real job logs. Everything else in this document was established
without credentials.
