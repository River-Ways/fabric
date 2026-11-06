# AVZ-29 — ADS GATE Closure Board

Successor candidate: `d2c6fbb3e3e35912a30f16ff832dc060057fcb49`
Branch: `release/ads-gate-candidate-r2`
Base: `1fb8f88c` | Parent: `f182ea21` (frozen, unaltered)

Every row states action, owner, closure test and next step. A row is closed only
with the evidence named in its closure test.

| # | Requirement | Status | Action | Owner | Closure test | Next step |
|---|---|---|---|---|---|---|
| 1 | Candidate identity anchors | CLOSED | Pin SHA/tree/parent/base and verify against remote | AI dev | `git ls-remote` + API agree on all four | none |
| 2 | Security control "Purge Git secrets" | CLOSED | Real history scan; exclude generated assets; sharpen patterns | AI dev | audit exit 2, 0 FAIL, 0 BLOCKED; negative controls fail when exclusions disabled | none |
| 3 | Secret detection preserved | CLOSED | Negative controls for real-shaped AWS/Stripe/GitHub tokens | AI dev | `secretScannerPrecision.test.ts` 8/8; disabling exclusions breaks it | none |
| 4 | Full regression at exact SHA | CLOSED | Typecheck, unit, build, lint, security suites | AI dev | unit 1397/1397 (149 files); build exit 0 | none |
| 5 | Database replay | CLOSED | Fresh PG15 + PG17 replay | AI dev | 466 migrations apply cleanly on both | none |
| 6 | Database suite accounting | CLOSED | Record 35/37 with 2 failures visible | AI dev | evidence doc states 35 passed / 37 total, 2 failed | none |
| 7 | Pre-existing failure proof | CLOSED | Fail identically on base `1fb8f88`; zero DB diff | AI dev | identical failures on clean base worktree | none |
| 8 | Exact-SHA CI execution | **BLOCKED** | Allocate a runner, then re-run at `d2c6fbb3` | Repository owner | CI run at exact SHA completes with allocated runners | restore quota or register a Windows x64 runner labelled `avenize-free`; run 42233685719 executes automatically |
| 9 | Independent review | **BLOCKED** | Grant a non-author read access; obtain attributable verdict | Repository owner | reviewer returns PASS/FAIL/BLOCKED per item at exact SHA | provide reviewer access |
| 10 | Payment lifecycle verification | **NOT STARTED** | Run controlled real payment + attribution check | Owner (last) | ledger settles, entitlement unlocks, attribution recorded | authorize transaction, amount, method, conditions |
| 11 | Production deployment | NOT AUTHORIZED | — | Owner | — | after 8, 9, 10 |

## Blocking summary

- **2 owner actions** gate the remaining evidence: runner allocation (#8) and
  reviewer access (#9).
- **1 owner decision** is deferred by instruction to last: payment verification
  (#10).
- No code-side blocker remains. Requirements 1–7 are closed with reproducible
  evidence at the exact SHA.
