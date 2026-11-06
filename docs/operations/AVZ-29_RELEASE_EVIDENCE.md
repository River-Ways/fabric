# AVZ-29 — ADS GATE Release Evidence Package

Generated: 2026-11-06
Scope: successor candidate `d2c6fbb3`, verified locally in isolated environments.
Production was not modified, migrated, deployed, promoted or tagged.

## 1. Candidate identity

| Field | Value |
|---|---|
| Repository | `akinsify00511-cpu/fabric` |
| Branch | `release/ads-gate-candidate-r2` |
| Successor SHA | `d2c6fbb3e3e35912a30f16ff832dc060057fcb49` |
| Parent (frozen candidate) | `f182ea2163e64ac969e5fddcdd051b23fd06afb2` |
| Base | `1fb8f88c7fe75e3e50b7be00b1b111ed6c2954d0` |

The previously frozen candidate `f182ea2` remains on
`release/ads-gate-candidate-recovery` and was NOT altered. The successor adds
exactly one commit (the security-control repair) on top of it.

## 2. Regression results — exact counts

Source and build:

| Gate | Result |
|---|---|
| Type check | exit 0 |
| Unit tests | **1397 passed / 1397, 149 files** |
| Production build | exit 0 |
| Lint | exit 0, 0 errors (pre-existing warnings only) |
| Secret scan | PASS (604 files) |
| Full security suite | exit 0, 6 entrypoint audits PASS |

Database suites — recorded as **35 passed / 37 total, 2 failed**:

- `14_operational_business_graph_e2e` — FAIL
- `16_cross_module_journeys` — FAIL

These two are NOT represented as passing. They are established as pre-existing
and unrelated to the candidate by three independent facts: neither is in the CI
gate list; the candidate changes zero database files; and both fail identically
on a clean worktree of base `1fb8f88`. Root cause is the absent `net` schema in
a bare PostgreSQL container (outbound-HTTP triggers). The result stands as
35/37 with the two failures visible.

## 3. Security control 2 — RESOLVED (was BLOCKED)

Previous state: `Purge Git secrets` = BLOCKED, permanently, because the control
assumed a history purge was needed without ever inspecting history.

Current state: **PASS**, with a real scan behind it.

What was proven:
- The reported match `AKIATYCACAMLQCQAUEBR` sits inside a 3,807,148-character
  base64 run in `public/tesseract/tesseract-core-lstm.wasm.js` that decodes to
  a WASM binary (`b'\x00asm\x01\x00\x00\x00...'`). No credential is present.
- Full history was fetched (`git fetch --unshallow`) and every blob reachable
  from any ref was scanned: 2,937 commits, 12,659 blobs, zero genuine secrets.
- The two other history hits are documentation quoting the false positive and
  an `anon`-role synthetic CI JWT (`sub: ci-pr-nonprod`), not a secret.

What changed:
1. Control 2 now performs a real history scan and returns PASS / FAIL, falling
   back to BLOCKED only when the clone is shallow (absence unprovable).
2. Generated-asset exclusion for `public/tesseract/`, `*.wasm.js`, `*.min.js`,
   mirroring the reviewed allowance already present in
   `scripts/security/audit-infrastructure.mjs`.
3. Pattern precision: environment indirection (`X=process.env.X`) and
   hyphenated placeholders (`your-key`) are no longer reported.
4. A narrow documented allowance for the Tesseract artifact and for AWS's
   reserved `AKIA...EXAMPLE` documentation key.

Genuine detection is preserved and proven by negative controls: a real-shaped
AWS key id, a `sk_live_` assignment and a GitHub token are all still detected;
disabling either exclusion fails the regression test.

## 4. Runner and CI evidence

| Run | Workflow | head_sha | Result |
|---|---|---|---|
| [42233721391](https://github.com/akinsify00511-cpu/fabric/actions/runs/42233721391) | Avenize Free CI Proof | `d2c6fbb3` | failure, `runner_id=0`, `steps=0` |
| [42233685719](https://github.com/akinsify00511-cpu/fabric/actions/runs/42233685719) | Free Self-Hosted Certification | `d2c6fbb3` | pending, no runner |
| [42226529747](https://github.com/akinsify00511-cpu/fabric/actions/runs/42226529747) | CI | `f182ea21` | failure, 0 of 16 jobs allocated |

Both a hosted `ubuntu-24.04` job and the self-hosted lane fail or stall before
runner allocation. `runner_id=0` with zero steps is failure before assignment;
it is not a code signal and it is not a pass.

## 5. Independent review — BLOCKED

`gh api repos/akinsify00511-cpu/fabric/collaborators` returns one collaborator,
the repository owner. No independent reviewer exists. Author-run verification is
not independent review and is not claimed as one.

## 6. Production status

Production was NOT modified, migrated, repaired, deployed, promoted, tagged or
published. No production database write occurred. No merge was performed. No
paid runner was purchased and no billing setting was changed.

## Gate decision

**ADS GATE: NO-GO.**

Source and security gates are clear: 0 FAIL, 0 BLOCKED, control 2 resolved with
real history evidence. Two mandatory conditions still lack evidence — exact-SHA
CI execution (runner unavailable) and independent review (no reviewer) — and
payment verification is deliberately not started. A YES is not manufactured.
