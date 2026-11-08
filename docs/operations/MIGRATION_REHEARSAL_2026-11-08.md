# Migration-safety rehearsal — 2026-11-08 (Automation C)

**Repository:** `akinsify00511-cpu/fabric`
**Candidate SHA:** `f058729da6e6ea8b010dc10d445b887e123dc591` (`main`, depth-1 clone)
**Database:** none available in this sandbox — see "Blocked checks". No disposable
PostgreSQL could be provisioned (`psql`/`pg_isready` absent, Docker daemon
unavailable, install prohibited by the environment contract).
**Production contact:** none. No production credential read.
**Verdict:** **NOT CERTIFIED** — the database-dependent half of the rehearsal is
**BLOCKED (no database in sandbox)** and no idempotency or RLS-surface claim can
be made from this run.

## Summary

| Step | Result | Evidence class |
| --- | --- | --- |
| Database probe (`pg_isready`, `psql -c 'select 1'`) | **BLOCKED** (exit 127, no client) | TEST-CONFIRMED |
| Docker daemon probe (`docker ps`) | **BLOCKED** (no daemon at `/var/run/docker.sock`) | TEST-CONFIRMED |
| Shim apply (`tests/database/ci_shim.sql`) | **BLOCKED** (needs database) | BLOCKED |
| Fresh apply of full chain (466) | **BLOCKED** (needs database) | BLOCKED |
| Idempotency replay | **BLOCKED** (needs database) | BLOCKED |
| Missing-object live baseline probe | **BLOCKED** (needs database) | BLOCKED |
| Prerequisites/privileges live probe | **BLOCKED** (needs database) | BLOCKED |
| Scope match (`validate_convergence_plan.py`) | PASS (exit 0) | TEST-CONFIRMED |
| Approved-set SHA-256 recompute (13/13) | PASS | TEST-CONFIRMED |
| Convergence guards (`test_convergence_guards.sh`) | PASS (21 passed / 0 failed) | TEST-CONFIRMED |
| Verifier negatives (`test_verifier_negatives.sh`) | PASS (8 passed / 0 failed) | TEST-CONFIRMED |
| Validator negative controls (NC1–NC4) | PASS — fails closed on every mutation | TEST-CONFIRMED |
| Shadowed-table / repair-coverage / contract-manifest | PASS | TEST-CONFIRMED |
| `check_migration_apply.py` | **BLOCKED** (exit 1, `psql` not found) | BLOCKED |
| GitHub Actions runner allocation | **BLOCKED** (`runner_id=0`, zero steps) | TEST-CONFIRMED |

No idempotency or RLS-surface claim is made. A pushed, honestly-scoped partial
run with the DB half marked BLOCKED is the deliverable here; a fabricated pass
is not.

## Commands and exit codes

```
# database probe (both must fail for a BLOCKED classification)
pg_isready                                                          # exit 127 (not found)
psql -c 'select 1'                                                  # exit 127 (not found)
docker ps                                                           # exit 1 (no daemon)

# no-database convergence checks (all pass, no network)
bash scripts/test_convergence_guards.sh                             # exit 0, 21 passed / 0 failed
bash scripts/test_verifier_negatives.sh                             # exit 0,  8 passed / 0 failed
python3 scripts/validate_convergence_plan.py                        # exit 0 (13-migration set printed)
python3 scripts/validate_convergence_plan.py --quiet                # exit 0
python3 scripts/check_shadowed_table_definitions.py                 # exit 0
python3 scripts/check_shadowed_repair_coverage.py                   # exit 0
python3 scripts/generate_contract_manifest.py                       # exit 0

# validator negative controls (throwaway plan/approved copies)
NC0 baseline (unmutated)                                            # exit 0
NC1 drop one entry from reviewed_apply_set                          # exit 5
NC2 reorder the reviewed_apply_set                                  # exit 5
NC3 mutate a SHA-256 in the approved snapshot                       # exit 8
NC4 corrupt a migration file on disk (hash mismatch)                # exit 8

# DB-dependent check, blocked
python3 scripts/check_migration_apply.py                            # exit 1 (FileNotFoundError: 'psql')

# runner evidence (read-only API)
gh api repos/.../actions/jobs/128655535714                          # runner_id=0, steps=0
```

Tool versions: `python3 3.13.15`, `bash 5.2.37(1)`, `git 2.47.3`, `gh 2.103.3`.

Input hashes (SHA-256):

```
9da198e92eb3e308bc8031161c8c70cf53203f6cf7297d490b4a0b74f881cd84  supabase/contract/convergence_plan.json
1b9688dbcb366eb0b06edd9091d55cea9628bf47619e98027a840fe993966b43  supabase/contract/convergence_plan.approved.json
ad4b2e06b1321247ee955d1d7c0bd91fd626c7fc5a0df2622bf5993f3f1a7cec  tests/database/ci_shim.sql
f427727b31fe0cc7d657f3bfb1f8ad2b10fb2706e3adb4934b77228653c052ee  scripts/validate_convergence_plan.py
28944dde929c2b6d5d56ae9267ad45029d73483302fd5b07f8aceb593a2486be  scripts/test_convergence_guards.sh
a7dab1be1a693f1153017b090e67727aac1cefe59f13cc760b0e99c28f11fdb8  scripts/check_migration_apply.py
9c5f30d60071c8b05700c2d6ceae5e42d3dda326900dc05e3393000a2ea76055  scripts/test_verifier_negatives.sh
```

## Blocked checks (no database in this sandbox)

The sandbox has no PostgreSQL server, no `psql`/`pg_isready` client, and no
running Docker daemon. Per the environment contract, no database was installed.
Every database-dependent step is therefore recorded **BLOCKED (no database in
sandbox)**, not PASS:

- disposable-database provisioning (`docker run postgres:15`);
- `tests/database/ci_shim.sql` apply;
- full-chain fresh apply and second-application idempotency replay;
- missing-object live baseline probe;
- live prerequisites/privileges probe;
- `tests/database/*.sql` suites (not run here, per the contract).

The chain length is 466 (`ls supabase/migrations/*.sql | wc -l`), the shim's
declared prerequisites are `pgcrypto`, `ltree`, roles `anon`/`authenticated`/
`service_role`, and schemas `auth`/`storage`/`supabase_migrations`
(SOURCE-CONFIRMED from `tests/database/ci_shim.sql`), but none of this was
executed against a live database in this run.

## Scope match (PASS)

`python3 scripts/validate_convergence_plan.py` exits 0 against the approved
snapshot: the proposed 13-migration set matches
`supabase/contract/convergence_plan.approved.json` exactly, order included, and
every per-migration SHA-256 re-checks. All 13 approved hashes were independently
recomputed from the files on disk and all match. No drift.

## Negative controls (PASS)

The convergence-plan validator was exercised against four deliberate mutations
on throwaway copies and fails closed on every one — it is a real control, not a
pass-everything check:

| Control | Mutation | Exit |
| --- | --- | --- |
| NC0 | none (baseline) | 0 |
| NC1 | drop one entry from the reviewed set | 5 |
| NC2 | reorder the reviewed set | 5 |
| NC3 | mutate a SHA-256 in the approved snapshot | 8 |
| NC4 | corrupt a migration file on disk (hash mismatch) | 8 |

`scripts/test_convergence_guards.sh` (21 assertions) and
`scripts/test_verifier_negatives.sh` (8 assertions) also pass with 0 failures.

## CI wiring gap (SOURCE-CONFIRMED)

The fail-closed controls are not enforced by blocking CI:

- `scripts/test_convergence_guards.sh` and `scripts/test_verifier_negatives.sh`
  are referenced by **no** workflow (`.github/workflows/`), so the fail-closed
  path can regress while CI stays green.
- `scripts/validate_convergence_plan.py` appears only in the `paths:` filters of
  `.github/workflows/schema-drift.yml` (lines 35, 66); no `run:` step invokes it,
  so it never executes.
- `scripts/check_migration_apply.py` **is** invoked
  (`.github/workflows/ci.yml:244`, and `scripts/verify-local-ci.sh:184`) but
  requires a Postgres service, so it cannot run in a database-less sandbox.

This is the same gap tracked by open issues **#643** and **#656** (wire the
fail-closed guards into blocking CI). No workflow was claimed to have executed:
GitHub Actions cannot allocate runners on this account. A sampled job
(`Migrations Apply Clean`, run `42456166639`, job `128655535714`) reports
`runner_id=0` and **zero steps** — infrastructure BLOCKED, never PASS.

## Carried-forward blockers (not re-verified this run)

These were established by prior rehearsals and remain open. This run does **not**
re-verify them (no database) and does **not** carry any prior `GO` forward:

- **B1 (P0)** chain not idempotent — 92/466 replay failures (#636, #640).
- **B2 (P0)** replay re-opens `public.user_xp` to `anon` (#645).
- **B3 (P0)** replay drops hardened tenant policies (#636, #640).
- **B4 (P0, UNRESOLVED)** #614 convergence-plan provenance not independently
  reproducible — `supabase/contract/verification_report.json` is gitignored, so
  the approved set cannot be regenerated from committed source. UNRESOLVED, not
  PASS.

## Not verified / gaps

- The entire database-dependent half of the method (steps 1–5 of the prompt) is
  BLOCKED in this sandbox. A future run with a reachable disposable database must
  re-execute it; no result is carried forward.
- Issue #614 provenance reproducibility — UNRESOLVED.
- GitHub Actions runner allocation — BLOCKED (infrastructure).

## Evidence standard

| Class | Items |
| --- | --- |
| SOURCE-CONFIRMED | CI-wiring gap; shim prerequisites; chain length; approved-plan contents and recomputed hashes |
| TEST-CONFIRMED | DB/Docker probes (blocked); scope match; guards 21/0; verifier negatives 8/0; validator negative controls NC0–NC4; shadowed-table/repair-coverage/contract-manifest; `runner_id=0` zero-step job |
| BROWSER-CONFIRMED | none |
| SECURITY-CONFIRMED | none (no security-team sign-off in this run) |
| INFERRED | none |
| UNRESOLVED | issue #614 provenance reproducibility |
| BLOCKED | shim apply, fresh apply, idempotency replay, missing-object live probe, prerequisites live probe, `check_migration_apply.py`, `tests/database/*.sql`, GitHub Actions runner allocation |

## Verdict

**NOT CERTIFIED.** The database-dependent verification is BLOCKED (no database in
this sandbox) and no idempotency or RLS-surface claim is made from this run. The
no-database controls (scope match, guards, negative controls) all pass, which is
necessary but not sufficient. Release gates stay closed until the chain is
rehearsed against a disposable database and #614, #636, #640, and #645 are
resolved and re-rehearsed.

No migration, contract file, or approved snapshot was edited. This document and
its evidence artifact are a draft for human review; the PR is not merged by any
automation.
