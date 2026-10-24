# Integrated-tree verification and authorization reconciliation

Date: 2026-10-23
Branch: `fix/rpc-authorization-gate-and-writer-closure` (merged with PR #610)
Merge commit: `e46cfdd` (parents `9f0a8ed` + `48edfbf`)

## Why this document exists

Two authorization defects were found that **exist only in the merged tree**. Each
side passed its own verification in isolation. That is the failure class an
integrated-tree check exists to catch, and it is the reason a merge cannot be
validated by re-reading two green branch reports.

## Verification method

Three trees were built on independent fresh `postgres:17` databases and measured
separately, so attribution could be settled by observation rather than by reading
the diff:

| Tree | Ref | Migrations applied |
|---|---|---|
| Mine (pre-merge) | `9f0a8ed` | 477/477 |
| PR #610 (pre-merge) | `48edfbf` | 496/496 |
| Merged | `e46cfdd` | 507/507 |

`scripts/check_migration_apply.py` refuses a database that already contains
`businesses`/`staff`, so each measurement started from a genuinely empty
database with only `tests/database/ci_shim.sql` applied.

## Defect 1 — a late GRANT re-opened three deliberately closed functions

`zzzzzzzzzzzzzzzzzzzzzzzzzz_output_column_shadow_closure.sql` (27-`z` prefix)
repaired eight functions and, as part of that, executed:

```sql
EXECUTE format('REVOKE ALL ON FUNCTION public.%s FROM anon, PUBLIC', fn);
EXECUTE format('GRANT EXECUTE ON FUNCTION public.%s TO authenticated', fn);
```

Three of those eight — `intelligence_capacity`,
`intelligence_process_bottlenecks`, `intelligence_risk_anomalies` — are
deliberately revoked from `authenticated` by PR #610's
`20260909231000_production_authenticated_rpc_surface_hardening.sql`, and
`tests/test_strict_tenant_rpc_closure.py` asserts they stay closed. Because the
27-`z` file sorts later in the chain, the `GRANT` silently overrode that closure.

Measured ACL for `intelligence_risk_anomalies`:

| Tree | `authenticated` EXECUTE |
|---|---|
| Mine | yes |
| PR #610 | no |
| Merged | yes ← the override |

The `GRANT` was also redundant: `998_create_all_missing_tables.sql` already
blanket-grants `authenticated` and sorts earlier. Removing it preserves the file's
actual purpose (closing the `anon`/`PUBLIC` default) without reopening the
revoked surface.

## Defect 2 — a suite drove a service-role-only RPC as an authenticated user

`tests/database/52_notification_recipient_business.sql` called
`broadcast_notification` under `SET ROLE authenticated`. Both
`zz_rpc_role_authorization_closure.sql` and PR #610's function-privilege closure
revoke it from `anon`/`authenticated`, and `04_rls_attack_suite.sql` asserts an
authenticated caller is **denied**. The suite therefore contradicted an
established, deliberately tested contract.

Suite 52's subject is recipient resolution — the fan-out must reach both members
of a business and nothing across the tenant boundary — not who may invoke the
RPC. It now calls the function as the owner, the way the server-side caller does.

## Post-fix posture (fresh full chain, 507/507)

| Function | `anon` | `authenticated` | `service_role` |
|---|---|---|---|
| `intelligence_capacity` | no | **no** | — |
| `intelligence_process_bottlenecks` | no | **no** | — |
| `intelligence_risk_anomalies` | no | **no** | — |
| `said_vs_used` | no | yes | — |
| `record_recommendation_outcome` | no | yes | — |
| `broadcast_notification` | no | no | yes |

Both halves matter. The three internal helpers are closed, while
`said_vs_used` and `record_recommendation_outcome` remain callable because
`src/lib/businessOS.ts` calls them from the browser. Closing the first group must
not close the second.

## Integrated-tree result

`bash scripts/verify-local-ci.sh --all` on the merged tree:

```
RESULT: PASS — every executed gate passed.
32 PASS / 0 FAIL / 0 BLOCKED, exit 0
```

- migrations 507/507 apply cleanly
- database suites 71 passed / 0 failed / 4 skipped
- unit tests 1668 passed across 190 files
- contract manifest deterministic (regeneration produces no diff)

## Authorization boundary verification

Suite 53 covers the approval chain with discriminating negative controls. It was
extended with two assertions:

- **14** — `PUBLIC` is revoked, not only `anon`. Functions are granted EXECUTE to
  `PUBLIC` by default and `anon` inherits it, so a `REVOKE` naming only `anon`
  leaves `has_function_privilege('anon', ...)` true. Without this the `anon`
  assertion can pass while `PUBLIC` still exposes the function.
- **15** — every recorded `approval_actions.action` is inside the CHECK
  vocabulary. The RPC receives `approved`/`rejected` while the constraint allows
  `approve`/`reject`, so the mapping is load-bearing; a wrong map aborts the
  decision rather than recording it.

Suite 53 is 15/15 on the integrated tree, and the negative control still
discriminates: reverting the seeding produces exactly the six expected failures
(1, 2, 6, 7, 8, 9), and restoring it returns 15/15. A test that passes with the
defect present would be worthless here.

## Standing blockers (unchanged, external)

- Live database apply is user-credential-gated. Production stays frozen.
- GitHub Actions runner allocation remains an account-level condition; local
  evidence is what this work reports.
