# User XP replay policy cleanup correction

Date: 2026-11-22

## Candidate identity

- Branch: `fix/get-my-channels-caller-tenant-guard-20261121`
- Base: `main` at `4c2f8565e3537491b9212b8e4d92f6a255358579`
- Code correction commit: `f0eab9cfbd7b579ab20321ac7fc0f10e607dd0fc`
- Code correction tree before this evidence note: `0aa60b248bc023df405dd866e49c469abcfc04cb`

## Finding and correction

The base migration `supabase/migrations/998_create_all_missing_tables.sql` creates the policy `Users can update their own XP`. The replay-closure migration initially dropped `Users can update own XP` (without `their`) but did not drop the exact 998-era name.

The closure then creates four canonical owner-scoped policies and asserts that exactly four policies remain. Without the exact drop, the historical UPDATE policy remains as a fifth policy and the closure's own verification raises, aborting the migration.

The migration now drops the exact 998-era policy name before creating the canonical four policies. The database regression also explicitly rejects all known historical user_xp policy names, including `Users can update their own XP`.

Files corrected:
- `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_user_xp_replay_privilege_closure.sql`
- `tests/database/65_user_xp_replay_privileges.sql`

## Verification boundary

- GitHub source read-back confirmed the exact historical policy creation in migration 998 and the exact cleanup in the candidate migration.
- Eleven focused source assertions executed against the retrieved branch files passed (11/11). These are source assertions, not PostgreSQL tests.
- PostgreSQL 15/17 fresh apply, second replay, grants/policy snapshot comparison, and database tests 59/65 have **not** been executed.
- No production database was contacted and no migration was applied.

## Next required verification

Run the candidate on disposable PostgreSQL 15 and 17, execute database regressions 59 and 65, apply the chain a second time, and compare effective grants and policy definitions. Keep the original WP3 87-entry replay baseline separate from all later measurements. Do not change production or the approved baseline.
