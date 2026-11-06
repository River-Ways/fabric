# AVZ-29 — ADS GATE Release Evidence Package

Generated: 2026-11-06
Scope: successor candidate `d2c6fbb3`, verified locally in isolated environments.
Production was not modified, migrated, deployed, promoted or tagged.

## 1. Candidate identity

| Field | Value |
|---|---|
| Repository | `akinsify00511-cpu/fabric` |
| Branch | `release/ads-gate-candidate-r2` |
| Successor SHA | `08057bb2d283333ca982de1773055499b68ecb24` |
| Tree SHA | `83424850f6985d89b31241e7fb2527c48eba7b75` |
| Parent | `b00712f750c95de78f935b4e6effdce6cdbba1cd` |
| Frozen candidate | `f182ea2163e64ac969e5fddcdd051b23fd06afb2` |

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


| Base | `1fb8f88c7fe75e3e50b7be00b1b111ed6c2954d0` |

The frozen candidate `f182ea2` remains on `release/ads-gate-candidate-recovery`
and was NOT altered; `b00712f7` (evidence + closure board) and `08057bb2`
(database guard repair) build linearly on top of it. Verified with
`git merge-base --is-ancestor`.

## 2. Regression results — exact counts

Source and build:

| Gate | Result |
|---|---|
| Type check | exit 0 |
| Unit tests | **1402 passed / 1402, 150 files** |
| Production build | exit 0 |
| Lint | exit 0, 0 errors (pre-existing warnings only) |
| Secret scan | PASS (604 files) |
| Full security suite | exit 0, 6 entrypoint audits PASS |

Database suites — **35 passed / 35 total, 0 failed** (includes both
`14_operational_business_graph_e2e` and `16_cross_module_journeys`).

The two suites that previously failed are now green, and the investigation
established they were **product defects, not environmental**:

- `14_operational_business_graph_e2e` (leg 4) — PASS
- `16_cross_module_journeys` (journey 8) — PASS

Root cause, measured on a freshly migrated database: the tenant closure injects
`PERFORM public.assert_business_access(p_business_id)` into every
authenticated-callable SECURITY DEFINER function accepting `p_business_id`, and
that helper raises on NULL. Eight such functions declare
`p_business_id uuid DEFAULT NULL` on purpose, so their documented default call
path raised `NOT_AUTHORIZED`. Affected and now verified working:
`create_invoice`, `record_invoice_payment`, `track_analytics_event`, and
`log_security_event` — the last being pre-auth login logging, which can never
supply a business id.

A second, distinct defect: the closure's injection filter omitted
`get_current_staff` while its own verification regex included it, so
`link_entities` (a self-guarding best-effort writer whose documented denial is to
return without writing) was injected with the raising assertion by mistake.

The earlier "environmental, absent `net` schema" explanation was **wrong**, and
that was demonstrated rather than asserted: the `net` schema is indeed absent
(0 rows in `information_schema.schemata`), four functions reference it, and
suite 14 still **passes** while emitting two `schema "net" does not exist`
warnings. The warnings are non-fatal noise from outbound-HTTP triggers, so they
were never the cause. The fix is
`zzzzzzzzzzzzzzzzzzzzzzzzzz_assert_null_scope_and_link_entities_guard_closure.sql`
(26 `z` characters, so it sorts last and wins over the closure's re-injection).

Security was re-verified after the fix, not assumed: the outsider is still
refused `NOT_AUTHORIZED`, a member still passes, and all 33 database suites —
including every tenant-isolation and RPC-authorization suite — are green.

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
| [42237190657](https://github.com/akinsify00511-cpu/fabric/actions/runs/42237190657) | Free Self-Hosted Certification | `b00712f7` | pending, no runner |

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

Source, security and database gates are now clear: 0 FAIL, 0 BLOCKED, 0 failed
database suites, control 2 resolved with real history evidence, and the two
formerly-failing database suites fixed at root cause. Two mandatory conditions
still lack evidence — exact-SHA CI execution (no runner allocation) and
independent review (no reviewer) — and payment verification is deliberately
deferred. A YES is not manufactured.
