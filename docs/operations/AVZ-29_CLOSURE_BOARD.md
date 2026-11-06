# AVZ-29 — ADS GATE Closure Board

Successor candidate: `5bebf3964dd57165657f3f5223007dd87048df97`

> **Which revision to cite.** The reviewed code is the branch
> `release/ads-gate-candidate-r2`. Three files outside `docs/`, in two commits,
> changed after the original fix commit
> `08057bb2d283333ca982de1773055499b68ecb24`:
> `dd6d6b76` (regenerated contract after the closure re-declared `link_entities`)
> and `25b9819a` (secret-scanner parity). Both are recorded in
> `AVZ-29_SECURITY_FINDING_RECONCILIATION.md` sections 10-11 with their
> negative controls. Do not cite `08057bb2` as "the code under review" without
> that qualification, and do not assume the branch is documentation-only after
> it. Resolve the head with `git rev-parse origin/release/ads-gate-candidate-r2`
> and re-run the local route there.


Branch: `release/ads-gate-candidate-r2`
Base: `1fb8f88c` | Parent: `b00712f7` | Frozen: `f182ea21` (unaltered)

Every row states action, owner, closure test and next step. A row is closed only
with the evidence named in its closure test.

| # | Requirement | Status | Action | Owner | Closure test | Next step |
|---|---|---|---|---|---|---|
| 1 | Candidate identity anchors | CLOSED | Pin SHA/tree/parent/base and verify against remote | AI dev | `git ls-remote` + API agree on all four | none |
| 2 | Security control "Purge Git secrets" | CLOSED | Real history scan; exclude generated assets; sharpen patterns | AI dev | audit exit 2, 0 FAIL, 0 BLOCKED; negative controls fail when exclusions disabled | none |
| 3 | Secret detection preserved | CLOSED | Negative controls for real-shaped AWS/Stripe/GitHub tokens | AI dev | `secretScannerPrecision.test.ts` 8/8; disabling exclusions breaks it | none |
| 4 | Full regression at exact SHA | CLOSED | Typecheck, unit, build, lint, security suites | AI dev | unit 1402/1402 (150 files); build exit 0 | none |
| 5 | Database replay | CLOSED | Fresh PG15 replay | AI dev | 467/467 migrations apply cleanly; closure idempotent x3 | none |
| 6 | Database suite accounting | CLOSED | Record 35/35 with 0 failures | AI dev | evidence doc states 35 passed / 35 total, 0 failed | none |
| 7 | Two failing DB suites root-caused | CLOSED | Investigate rather than waive | AI dev | both were PRODUCT defects (injected NULL assertion + link_entities mis-injection); fixed, both now PASS | none |
| 8 | Exact-SHA CI execution | **BLOCKED** | Allocate a runner, then re-run at `5bebf396` | Repository owner | CI run at exact SHA completes with allocated runners | restore Actions quota or register a Windows x64 runner labelled `avenize-free`; run 42241287418 executes on allocation |
| 9 | Independent review | **BLOCKED** | Grant a non-author read access; obtain attributable verdict | Repository owner | reviewer returns PASS/FAIL/BLOCKED per item at exact SHA | provide reviewer access |
| 10 | Payment lifecycle verification | **NOT STARTED** | Run controlled real payment + attribution check | Owner (last) | ledger settles, entitlement unlocks, attribution recorded | authorize transaction, amount, method, conditions |
| 11 | Production deployment | NOT AUTHORIZED | — | Owner | — | after 8, 9, 10 |

## Blocking summary

- **2 owner actions** gate the remaining evidence: runner allocation (#8) and
  reviewer access (#9). Both are account-level; neither is a repository defect.
- **1 owner decision** is deferred by instruction to last: payment verification
  (#10).
- No code-side blocker remains. Requirements 1–7 are closed with reproducible
  evidence at the exact SHA, and the two database suites that were failing are
  fixed at root cause rather than waived.
