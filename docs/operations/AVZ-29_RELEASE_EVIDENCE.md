# AVZ-29 — ADS GATE Release Evidence Package

Generated: 2026-11-06
Scope: exact candidate `f182ea2`, verified locally in isolated environments.
Production was not modified, migrated, deployed or promoted.

## 1. Candidate identity

| Field | Value |
|---|---|
| Repository | `akinsify00511-cpu/fabric` |
| Branch | `release/ads-gate-candidate-recovery` |
| Candidate SHA | `f182ea2163e64ac969e5fddcdd051b23fd06afb2` |
| Tree SHA | `baccfb187f2196f2cabc8b57e8ffba65cdc16385` |
| Base / parent | `1fb8f88c7fe75e3e50b7be00b1b111ed6c2954d0` |
| Commits ahead | 1 |
| Files changed | 6 (+147 / -8) |

All four anchors verified against the remote:
- `git ls-remote origin refs/heads/release/ads-gate-candidate-recovery` -> `f182ea2...`
- `gh api .../commits/f182ea2` -> tree `baccfb1...`
- local `rev-parse HEAD^{tree}` -> `baccfb1...`
- `git ls-remote origin refs/heads/main` -> `1fb8f88...`

## 2. Base and branch

Base `1fb8f88c` (main), candidate is exactly one commit ahead. Worktree clean.
No amend, rebase, reset, cherry-pick, regenerate or replacement was performed.

Changed files:
```
deno.lock                              |  2 +-
package-lock.json                      |  6 +++---
package.json                           |  2 +-
scripts/ads-readiness-gate.mjs         |  7 ++++---
scripts/lib/runner-labels.mjs          | 44 ++++++++++++++++++++++++++
tests/unit/runnerLabelMatching.test.ts | 94 +++++++++++++++++++++++++++
```

## 3. Exact workflow run URLs and conclusions

| Run | Workflow | head_sha | Event | Conclusion |
|---|---|---|---|---|
| [42226529747](https://github.com/akinsify00511-cpu/fabric/actions/runs/42226529747) | CI | `f182ea2...` | workflow_dispatch | failure — attempt 2 |
| [42227300090](https://github.com/akinsify00511-cpu/fabric/actions/runs/42227300090) | Avenize Free Self-Hosted Certification | `f182ea2...` | workflow_dispatch | queued (never allocated) |

## 4. Runner allocation evidence

CI run 42226529747 attempt 2: `jobs=16, allocated=0, zero_steps=16`.
Self-hosted run 42227300090: job `certify`, `runner_id=0`, `steps=0`, labels
`[self-hosted, Windows, X64, avenize-free]`, status `queued`.

`runner_id=0` with zero executed steps means the failure occurred BEFORE runner
assignment. It carries no information about candidate code quality, and it is
NOT a pass.

Runner management is not reachable from this environment:
`GET actions/runners` -> HTTP 403; `POST actions/runners/registration-token` -> HTTP 403.
No runners were purchased and no billing was changed.

## 5. Source and build gates

| Gate | Command | Result |
|---|---|---|
| Type check | `npx tsc -b --force` | exit 0 |
| Lint | `npx oxlint` | exit 0, 0 errors (31 pre-existing warnings) |
| Unit tests | `npx vitest run` | 1389/1389 passed, 148 files |
| Production build | `npm run build` | exit 0 |
| Localization catalog | `npm run avenize:localization:gate` | passed |
| Localization format | `npm run avenize:localization:format-gate` | passed |
| Runner-label matcher | `npx vitest run tests/unit/runnerLabelMatching.test.ts` | 17/17 passed |
| Negative control | matcher disabled | 5 failed / 12 passed (control holds) |
| Secret scan | `npm run security:secrets` | PASS, 604 files |
| Static security | `npm run security:asal5` | PASS |
| Full security suite | `npm run security:all` | exit 0, 6 entrypoint audits PASS |
| Governance (security) | `npm run avenize:governance:security` | 100% (5/5), RELEASE APPROVED, P0-P4=0 |

Node 24.21.0, npm 11.21.0, deno 2.9.6.

## 6. PostgreSQL 15 replay

Server 15.19 (Debian 15.19-1.pgdg13+2), isolated container, fresh database.
`python3 scripts/check_migration_apply.py` -> **PASS: every migration applies cleanly.**
466 migration files. New failures: 0.

## 7. PostgreSQL 17 replay

Server 17.11 (Debian 17.11-1.pgdg13+2), isolated container, fresh database.
`python3 scripts/check_migration_apply.py` -> **PASS: every migration applies cleanly.**
466 migration files. New failures: 0.

PG15 and PG17 evidence kept separate; both replay clean.

## 8. RLS, tenant-isolation and journey evidence

37 database suites executed on the PG15 replay database.

- 35 PASS, including the full CI-gated set: 04, 08, 09, 17-23, 25-44.
- 2 FAIL: `14_operational_business_graph_e2e`, `16_cross_module_journeys`.

The 2 failures are **pre-existing and not candidate regressions**, established
by three independent facts:
1. Neither suite is in the CI gate list in `scripts/verify-local-ci.sh`.
2. `git diff 1fb8f88..f182ea2 -- supabase/ tests/database/` is EMPTY — the
   candidate changes zero database files.
3. Both suites were executed against a clean worktree of base `1fb8f88` on a
   separate fresh PG15 database and FAIL there identically.

Root cause is environmental in the replay harness (the `net` schema used by
outbound HTTP triggers is absent in a bare PostgreSQL container), not a product
defect. Reported as pre-existing, not waived.

## 9. Edge-function results

`bash scripts/check_edge_functions.sh` -> exit 0, "edge function tests: PASS",
21/21 checks passed.

## 10. Security findings and closure evidence

| Finding | Status | Evidence |
|---|---|---|
| Secret scanning (604 files) | PASS | no tracked secrets |
| Static ASAL-5 security gate | PASS | exit 0 |
| Payment entrypoint audit | PASS | owner/admin-only, server-priced, ledger-backed, replay/race guarded |
| Invitation entrypoint audit | PASS | strict payload, fixed origin, escaped HTML |
| Transcription audit | PASS | bounded payload, tenant-bound media lookup |
| Campaign send audit | PASS | strict input, role gate, atomic claim |
| Email service audit | PASS | atomic claim, idempotency, recipient sync |
| Currency conversion audit | PASS | missing rates fail closed |
| ASVS-aligned audit | 11 PASS / 7 WARN / 1 BLOCKED / 1 N/A | see below |
| "Purge Git secrets" | BLOCKED | see below |

The single BLOCKED control is **"Purge Git secrets"**. It flags two vendored
Tesseract WASM loader artifacts (`public/tesseract/tesseract-core-lstm.wasm.js`,
`tesseract-core-relaxedsimd-lstm.wasm.js`). The flagged strings are C++ mangled
symbol names (`_ZN9tesseract...`), not credentials. Both files were present at
the grafted base `1fb8f88` and are untouched by the candidate. The control
remains BLOCKED because it requires Git history rewrite, which is a
repository-owner action and is explicitly out of scope here.

## 11. Dependency advisory verification

| Field | Value |
|---|---|
| Package | `dompurify` |
| Resolved version | 3.4.17 (installed, locked, override `^3.4.17`) |
| Advisory range | previously `<=3.4.16` (critical) |
| Production audit | `npm audit --omit=dev` -> **0 vulnerabilities** |
| Shipped in bundle | `dist/assets/purify.es-B7SQ8EAD.js`, contains `3.4.17` |
| Consumer | jspdf 4.2.1 (PDF export path) |

Reproduced this session, not carried forward.

## 12. Independent review — BLOCKED

`gh api repos/akinsify00511-cpu/fabric/collaborators` returns exactly one
collaborator: `akinsify00511-cpu`, role `admin`.

No independent reviewer has reviewed this candidate. Author-run verification is
NOT independent review and is not claimed as such.

Required to unblock: grant a reviewer who did not author the candidate read
access to the repository, then have them inspect the source and evidence at the
exact SHA.

## 13. Remaining release conditions

1. **Exact-SHA CI must genuinely execute and pass.** Blocked on runner
   allocation (hosted quota) or registration of a Windows x64 self-hosted
   runner carrying `avenize-free`. Owner action.
2. **Independent review of the exact candidate.** Blocked on reviewer access.
   Owner action.
3. **Payment lifecycle verification.** Not started by instruction. Requires
   explicit owner authorization of transaction, amount, method and conditions.
4. **"Purge Git secrets" control.** BLOCKED, owner action (history rewrite),
   false positive on vendored WASM.

## 14. Production status

Production was NOT modified, migrated, repaired, deployed, promoted, tagged or
published. No production database write occurred. No merge was performed. No
paid runner was purchased and no billing setting was changed.

All database verification used isolated PostgreSQL 15 and PostgreSQL 17
containers on non-default ports.

## Gate decision

**ADS GATE: NO-GO.**

Source gate: clear (0 failures). Two mandatory conditions remain without
evidence (exact-SHA CI execution, independent review), payment verification is
deliberately not started, and one security control is BLOCKED on an owner
action. A YES is not manufactured.
