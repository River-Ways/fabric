# CI auth-role shim and AI role seeding regression

Date: 2026-11-18

## Defect

The PostgreSQL CI shim implemented `auth.role()` as a constant `authenticated` value. The new `seed_ai_roles(uuid)` regression sets a `service_role` JWT claim and expects the trusted server path to reach the table constraint, but the constant shim made the function take the authenticated-user branch and reject the call with SQLSTATE 42501.

The regression file also existed on `main` but was not invoked by the `database-tests` job.

## Change

- `tests/database/ci_shim.sql`: derive `auth.role()` from `auth.jwt()->>'role'`, retaining `authenticated` as the no-claim default for existing CI behavior.
- `tests/database/64_seed_ai_roles_tenant_admin_guard.sql`: assert that authenticated and service-role claims are resolved by the shim before exercising the respective authorization paths.
- `.github/workflows/ci.yml`: run test 64 after the complete migration chain and existing database regression sequence.

## Verification boundary

Source-level replacement anchors were checked for uniqueness before updates. The changed files were read back from GitHub after commit creation. No PostgreSQL client/server, Docker, Cargo, or Rust compiler is available in this execution environment. The SQL regression and migration chain were **not executed locally**. GitHub Actions currently allocates no runner for the affected jobs (runner ID 0, zero steps); no CI pass is claimed.

No production database, migration, deployment, billing, runner allocation, credential, or payment operation was performed.
