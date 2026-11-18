# AI agent seed idempotency closeout — 18 November 2026

## Exact source identity

- Inspected `main`: `36f0c4a9c70c779da32d0b8562c86971a23501c7`
- Main tree: `0464b60443b082d77c4a7924505638fc4cb5bd82`
- Parent of the test-only main commit: `488ba14477102931a9ac97c60a7c4c5175eaf0cd`
- New working branch: `fix/ai-agent-seed-idempotency-20261118`, based on the exact main SHA above.

## Finding

The 18 November mainline migration restores the tenant owner/admin guard and grants authenticated execution for `seed_ai_roles(uuid)`. However, the canonical `ai_agents` table created in migration 065 has only its surrogate `id` primary key; it has no unique key on `(business_id, role)`.

Consequently, the function's prior `ON CONFLICT DO NOTHING` does not make repeated seeding idempotent: each call generates fresh row IDs and can insert another copy of all eight roles. The UI's empty-list check is not a concurrency-safe database invariant.

## Read-only production observation

A catalog-only query against the production project found:

- `ai_agents` has RLS enabled and is owned by `postgres`.
- No valid unique index covers `(business_id, role)`.
- At query time there were zero duplicate business/role groups and zero excess rows.
- The deployed `seed_ai_roles(uuid)` was still the older SECURITY DEFINER definition with ACL limited to `postgres` and `service_role`; it did not yet contain the new authenticated owner/admin guard.
- The new 18 November migration was not present in the production migration ledger.

This was read-only catalog and aggregate inspection. No business rows, AI-agent contents, secrets, or production writes were accessed.

## Implementation on this branch

- Add a fail-closed preflight that refuses to create the uniqueness invariant if duplicate business/role groups exist. It does not delete, merge, or choose a winner for existing rows.
- Add a unique index on `(business_id, role)`.
- Re-declare `seed_ai_roles(uuid)` with an explicit `ON CONFLICT (business_id, role) DO NOTHING` target while retaining the tenant owner/admin guard and trusted `service_role` path.
- Add a PostgreSQL regression covering owner/admin success, repeated-call idempotency, regular-staff denial, cross-business owner denial, non-member denial, and the service-role path.
- Wire both the existing seed-guard test 64 and new idempotency test 65 into `scripts/verify-local-ci.sh --with-db`.

## Verification and remaining gate

The GitHub-hosted workflows on the current main SHA `36f0c4a9...` concluded failure, but the run records must be interpreted with their job-step data; a red run with no allocated runner is not a code-test failure.

This execution environment has Node/npm and Git, but no `psql`, Docker, `cargo`, or `rustc`. Therefore the PostgreSQL 15/17 migration replay and the new SQL regression have **not** been executed here. They must run on a disposable database before merge. The production catalog observation is not a substitute for PostgreSQL replay.

No production migration, write, deployment, merge, runner allocation, billing change, or payment action was performed.


## Exact branch evidence

- Initial implementation commit: `bc531519ecd3692f2a0b5e0e99c20fd881c01722`, tree `955c640dad355503e5c0ce96fb922c373fa65a85`.
- Verification refinement commit: `724c2e6f43350b79c64b244c79cdb65a147b860f`, tree `5bc6d194efafb87040fc029a34c497d492b7fdc5`.
- The refinement validates the named index if it already exists and adds a direct unique-index negative control to the SQL regression.
- Files changed: `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_ai_agents_business_role_idempotency.sql`, `tests/database/65_ai_agent_seed_idempotency.sql`, `scripts/verify-local-ci.sh`, and this evidence document.
- Read-back/static invariant checks: **14/14 passed** (migration preflight/order, exact index guard, explicit conflict target, test transaction/rollback and role matrix, service-role fixture availability, and test-runner wiring).
- These 14 checks are source/read-back assertions, **not PostgreSQL execution**. No SQL migration or database regression was executed.
- GitHub Actions for this branch head returned zero workflow runs; no exact-head CI result exists.
- The branch is two commits ahead of current `main`, zero behind, and remains unmerged.
