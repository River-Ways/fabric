# Production Supabase probe target pin — 2026-11-28

## Status

Branch-only security hardening. No production probe, credential read, auth-user operation, database write, migration, deployment, or payment was executed.

## Finding

The production column verifier, production contract verifier, and governance certification script accepted `SUPABASE_URL` from the environment (or the public application bundle) and then sent the supplied API key / service-role key to that URL. The target was not pinned to Avenize's actual production Supabase project.

This mattered especially for `scripts/governance/production_certification.py`: after connecting, it can provision a temporary auth user and toggle a Riverways operator allowlist entry before cleaning up. That script was not run.

The repository's production project is documented as `kgsgqvatyleetyquffya.supabase.co`.

## Implementation

- Added `scripts/production_supabase_target.py` with a single exact production-host allowlist.
- Require HTTPS and the exact Avenize production Supabase hostname.
- Reject userinfo, non-default ports, paths, query strings, fragments, malformed ports, missing values, and lookalike domains.
- Return the canonical project URL only after validation.
- Apply the guard before credential selection or network activity in:
  - `scripts/verify_production_columns.py`
  - `scripts/verify_production_contract.py`
  - `scripts/governance/production_certification.py`
- Add positive, adversarial URL tests and fail-before-network tests for all three callers.
- Wire the regression test into canonical GitHub CI and the zero-cost local CI script.

Local/staging projects must use separate non-production verification tooling; they are intentionally not accepted by these production verifiers.

## Exact repository identities

| Identity | SHA / tree |
|---|---|
| Base main | `ee853666ec98fde08273db0f83dad35f6829b227` |
| Base main tree | `5e585da392eea10620c3b3d3c2d262a9e3d6702d` |
| Implementation commit | `00cfee05410754dab65a96cbcc52d6a01bbd3e32` |
| Implementation tree | `dce8d2d1691d99e9c2874349599d1b0fb8428a27` |
| Test refinement commit | `4296e22f2237e6200056e87da3f591f9284c97cf` |
| Test refinement tree | `99d4c35475d1ee39ebac3e1ea628880171575007` |

The evidence-document commit is intentionally separate from the code/test identities above.

## Verification actually executed

- Exact helper and test Git blob hashes were read back from GitHub and matched local copies:
  - helper: `73743f45edae2248ce1ac91608e9dd9a141fd1c1`
  - test: `9967f4565fbafbb6292b6e5d7a42c658a0c8ccb1`
- `python3 -m py_compile` on the exact helper and test blobs: PASS.
- Helper URL unit tests: **4/4 PASS** (valid canonical/trailing-slash/case/443 forms; missing and non-string values; HTTP/lookalike/foreign hosts; userinfo/port/path/query/fragment/malformed port).
- GitHub exact-branch source read-back assertions: **10/10 PASS**, covering blob identities, guard ordering before key/network use, fail-closed exit behavior, and CI/local-CI wiring.

## Not yet verified

- The three caller-level fail-before-network tests are committed but were not executed in this isolated helper-only test environment.
- Full Python suite, Node/Vite build, PostgreSQL 15/17 replay, browser QA, and GitHub Actions execution remain unverified.
- Recent GitHub workflow jobs have recorded no executable steps; runner allocation remains an external blocker. A red workflow conclusion with no steps is not a source-test failure and is not a pass.

## Safety

No production URL was contacted. No service-role key or other credential was loaded. No temporary user, operator allowlist, database, billing, or payment operation was initiated.
