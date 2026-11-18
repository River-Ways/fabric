# AI role seeding idempotency — 18 November 2026

## Finding

The current ai_agents table has only its row ID primary key; the migration chain does not define a unique (business_id, role) constraint. The existing seed_ai_roles(uuid) implementation used ON CONFLICT DO NOTHING, which therefore did not prevent two concurrent first-load calls from inserting duplicate canonical roles.

GovernanceHub calls the RPC after an empty ai_agents read. Two concurrent first-load requests can both observe the empty set.

## Change on this branch

- Replaces the final seed_ai_roles(uuid) definition with a transaction-scoped advisory lock keyed by business ID.
- Uses NOT EXISTS under that lock to insert only missing canonical roles.
- Preserves owner/admin authorization and the trusted service_role path.
- Adds a disposable-database regression for owner repeated calls, admin calls, ordinary-staff denial, exact role-set cardinality and the lock/idempotency definition.
- Wires both the existing tenant-admin guard test (64) and the new idempotency test (65) into GitHub CI and scripts/verify-local-ci.sh.
- Ports the existing zero-credential convergence guard and production-verifier negative-control job from #770 into the current-main CI workflow, and exposes both as local source-level gates.

## Safety and verification status

- Branch starts from main commit 36f0c4a9c70c779da32d0b8562c86971a23501c7.
- No production database was contacted or modified.
- No migration was executed.
- PostgreSQL runtime verification is pending because this execution environment has neither psql nor a PostgreSQL server/Docker runtime.
- GitHub Actions currently fails before job steps (runner_id=0, steps=null); no CI result is inferred.
- This change does not deduplicate historical duplicate rows. It prevents this RPC from adding new duplicates; any existing-data cleanup requires a separate reference-aware review.
- No migration baseline or replay evidence was changed.
