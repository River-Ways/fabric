# Release Assurance Certificate — candidate `c3bca7d8`

**Status: NOT ISSUED — certification has not passed.**
This document records the frozen candidate, the evidence gathered so far, and the
owner actions still required. It is not a release approval.

## 1. Frozen candidate identity

| Field | Value |
| --- | --- |
| Commit | `c3bca7d81035abdf80da08c7ce6cb6e97ff1abdc` |
| Tree | `f3923ecfdde5351a6bd6920e1ea867947cf0690b` |
| Branch | `fix/onboarding-theme-persistence` |
| Base (merge-base) | `4ff679b` |
| Pull request | #699 — **draft, unmerged** |
| Working tree | clean |
| Earlier candidate | `5815259fa3caf2082f80b66e2982dd55de3ea16f`, tree `e4200c283036c1b0809e0896053172993d494852` — preserved, verified ancestor (all later work additive) |
| Superseded identity | `1be9b3b7…` (valid revision, but not the tip after a later docs commit) |

No further commits, branch moves, or additional implementation work belong in
this candidate. The identity above is the release-assurance baseline.

## 2. Local verification (re-run on `c3bca7d8`)

| Check | Command | Result |
| --- | --- | --- |
| Type check | `npx tsc -b --noEmit` | exit 0 |
| Unit tests | `npx vitest run` | **153 files / 1419 tests passed** |
| Production build | `npm run build` | exit 0 |
| Governance | `npm run avenize:governance` | 91.7% (22/24) — **RELEASE APPROVED** |
| Contract manifest | `python3 scripts/generate_contract_manifest.py` | deterministic (no diff vs committed) |

**Non-blocking failure, pre-existing:** `security.dependency` FAILs — a P2,
non-blocking npm-audit check on the production dependency surface. The candidate
changes **no** `package.json` / lockfile, so this is independent of the candidate
and does not gate the release. `edge.functions` reports UNKNOWN locally because
`deno` is not installed in this environment.

## 3. Security evidence gathered

### 3.1 TruffleHog (v3.99.8)
| Scope | Result |
| --- | --- |
| Filesystem (all files) | 1 verified — a GitHub token in **local `.git/config`** (the agent's own push credential; not in the repo or its history). Removed; rescan 0. |
| Git history (`git file://.`) | 0 verified |
| Candidate range (`--since-commit 4ff679b`) | 0 |
| Unverified findings | 30 — all in `node_modules/` plus one doc example and one test fixture (placeholders) |

No secret value was printed, transmitted, or rotated.

### 3.2 Blind independent review (two reviewers)
- Both returned independently: **no critical or high severity defect** introduced
  by the candidate.
- **Disagreement resolved by reproduction, not averaged:** `deals.owner_id` could
  reference another tenant's staff row. Reviewer A rated it reachable; Reviewer B
  rated it pre-existing. Reproduction showed both are partly right — the FK
  weakness pre-exists, and this candidate's CRM change is the first writer that
  produces it. Treated as a candidate-level defect.
- Fixed in `b7728a52` (also `bridge_task_project` for the task→project path);
  regression suite 17/17 with a **negative control** failing 9/17 against pre-fix
  code.

### 3.3 Anti-cloning / IP exposure
- Source maps **not** built (`sourcemap: false`; 0 `.map` in `dist`) and not
  served in production (live `/assets/index-*.js.map` returns the SPA HTML shell).
- Live security headers on both hosts: HSTS, CSP (`frame-ancestors 'none'`),
  `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `Referrer-Policy`.
- **Cloudflare account-level configuration (WAF, rate limiting, bot management)
  is inaccessible without an owner-scoped token and is NOT verified.**

## 4. Owner-action gates — all OUTSTANDING

None of these may be reported as complete until the evidence exists.

| # | Action | Required evidence | Status |
| --- | --- | --- | --- |
| 1 | Assign an independent **human reviewer** | Review against `c3bca7d8`, with findings and disposition | **OUTSTANDING** |
| 2 | Provide a **narrowly scoped Cloudflare token** | Account-level audit results; permissions and scope documented | **OUTSTANDING** |
| 3 | Restore **hosted CI runner allocation** | CI run against the exact frozen commit | **OUTSTANDING** |
| 4 | **Payment sandbox verification** (last) | Final transaction-path evidence, after the other gates | **OUTSTANDING** |

## 5. River Ways onboarding — separate operational track

River Ways is the intended first **genuine** operating business. Verified: no
synthetic River Ways business exists in the tree; "riverways" appears only as the
platform-operator identity. This is a real production onboarding, not a seed.

Preconditions before execution:
1. Confirm the actual owner account and intended business identity.
2. Confirm the provisioning function and migration state against `c3bca7d8`.
3. Verify the exact production target and backup/recovery procedure.
4. Obtain explicit authorization for the production database operation.
5. Execute once; verify organization, business, founder staff row, owner
   membership and `#general` channel.
6. Confirm the owner can sign in and reach the correct workspace.

Not executed. Production migrations are **not** applied.

## 6. Verdict

**Implementation progressing; release certification NOT PASSED.** The candidate
is frozen and locally verified. Human review, the Cloudflare account audit,
hosted CI, and payment verification remain outstanding, and the River Ways
onboarding remains an owner-authorized operational action.
