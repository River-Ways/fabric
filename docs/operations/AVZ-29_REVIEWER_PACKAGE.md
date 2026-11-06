# AVZ-29 — Independent Review Package

## What is being reviewed

| Field | Value |
|---|---|
| Repository | `akinsify00511-cpu/fabric` |
| Branch | `release/ads-gate-candidate-r2` |
| Candidate | `d32cd751` (tree recorded at review time) |
| Base | `1fb8f88c` |
| Frozen predecessor | `f182ea21` (branch `release/ads-gate-candidate-recovery`) |

Verify ancestry yourself before reviewing anything:

```
git fetch origin release/ads-gate-candidate-r2
git merge-base --is-ancestor f182ea2163e64ac969e5fddcdd051b23fd06afb2 \
  origin/release/ads-gate-candidate-r2 && echo "linear descent: OK"
git rev-parse origin/release/ads-gate-candidate-r2^{tree}
```

## The three changes that need adversarial scrutiny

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



### 1. `scripts/security_launch_audit.py` — secret-scanning control

A flagged string (`AKIATYCACAMLQCQAUEBR`) is an AWS-key-pattern match **inside a
3,807,148-character base64 run** that decodes to a WASM binary (`\x00asm` magic)
in the vendored `public/tesseract/tesseract-core-lstm.wasm.js`. No credential is
present.

What changed: a generated-asset exclusion mirroring the existing
`scripts/security/audit-infrastructure.mjs` allowance, sharper regex (environment
indirection and hyphenated placeholders no longer reported), an AWS reserved
example-key rule, and a real Git-history scan replacing a permanently-BLOCKED
control.

**What to attack:** does the exclusion hide a real secret? The negative controls
in `tests/unit/secretScannerPrecision.test.ts` assert a real-shaped AWS key id, a
`sk_live_` assignment and a GitHub token are still detected. Try to defeat them.
Confirm the exclusion is path-and-extension scoped, not a blanket suppression.

### 2. `zzzzzzzzzzzzzzzzzzzzzzzzzz_assert_null_scope_and_link_entities_guard_closure.sql`

The tenant closure injects `PERFORM public.assert_business_access(p_business_id)`
into every authenticated-callable SECURITY DEFINER function accepting
`p_business_id`, and that helper raises on NULL. Eight functions declare
`p_business_id uuid DEFAULT NULL` deliberately, so their documented default call
path raised `NOT_AUTHORIZED` — including `log_security_event`, which runs before
a session exists.

The fix wraps the injected line in a NULL guard **for those functions only**, and
restores `link_entities` (mis-injected because the closure's filter omitted
`get_current_staff`).

**What to attack, in priority order:**

1. **Does the NULL allowance open a cross-tenant hole?** The claim is that each
   affected function guards itself. Attempt: as an outsider with a valid session,
   call each of the eight with `NULL` and with a foreign business id, and confirm
   no write or read succeeds. The highest-risk case is `cost_governor_rollup`,
   which treats NULL as "all businesses" — the claim is that it is reachable only
   by `service_role`. Verify that grant.
2. **Is the migration durable?** The closure re-injects on every apply. Confirm
   the new file sorts last (26 `z` characters) and that re-applying the chain does
   not restore the defect.
3. **Does `link_entities` still deny correctly?** It must write for a no-JWT
   internal caller and refuse a browser non-member **by returning**, not raising.
4. **Was any test weakened to make this pass?** One test file changed:
   `tests/database/14_operational_business_graph_e2e.sql`. The change accepts
   either denial shape (`42501` or graceful return) while still asserting **no row
   was written**. Judge whether that preserves the security property or dilutes it.

### 3. The database-suite accounting correction

An earlier revision of the evidence package recorded the two failures as
environmental (absent `net` schema). That was **wrong** and is corrected in place.
The failures were product defects. Confirm the corrected account is the accurate
one by reproducing the failures against the base and the passes against the head.

## Evidence to inspect

| Artifact | What it should show |
|---|---|
| `docs/operations/AVZ-29_RELEASE_EVIDENCE.md` | Full gate matrix at the exact SHA |
| `docs/operations/AVZ-29_CLOSURE_BOARD.md` | Per-requirement status, owner, closure test |
| `tests/unit/tenantAssertionNullScope.test.ts` | 5 assertions; fails 5/5 with the migration removed |
| `tests/database/14_*.sql`, `16_*.sql` | The two suites that failed and now pass |

## Required output

Return a verdict per item — **PASS**, **FAIL**, or **BLOCKED** — with the exact
command and output that supports it. A verdict of PASS on item 2 is not
acceptable without an explicit cross-tenant attempt. Report anything you could
not test as BLOCKED with the reason, rather than assuming it works.

## Independence

This package was prepared by the author. An author-run check is not independent
review. The reviewer must be a person or agent that did not write the changes.
