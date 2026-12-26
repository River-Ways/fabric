# RPC Inventory Reconciliation

**Status:** source-level reconciliation in progress; no live database ACL audit performed in this pass.  
**Repository branch:** `compliance/global-assurance-foundation-20261226`  
**Assessment date:** 2026-12-26

## 1. Why the generated counts are not a vulnerability count

The checked-in `supabase/security/SECURITY_DEFINER_INVENTORY.md` reports 417 latest-definition functions, 271 SECURITY DEFINER functions, 271 flagged functions and 77 `BIZID_UNGUARDED` flags. The companion attack matrix labels the P0 class as a real cross-tenant leak class.

Those values are static-analysis output. They are not a count of confirmed exploitable vulnerabilities and must not be used as such without reconciling the final definitions and effective grants.

The source tree contains later authorization-closure work:
- `supabase/migrations/zz_rpc_tenant_guards_closure.sql` adds a tenant membership guard to a broad set of business-ID RPCs.
- `supabase/migrations/zz_rpc_role_authorization_closure.sql` adds role/capability checks for sensitive operations, including approval authority inspection, subscription cancellation and invitation creation.
- `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` repairs a missing `assert_business_access(uuid)` helper, adds further tenant guards and revokes authenticated execution from selected internal-only functions.
- `tests/database/32_tenant_rpc_authorization.sql` tests the helper, representative tenant-denial cases, internal-only EXECUTE revocation and service-role positive controls.
- `tests/database/33_unprotected_table_rls.sql` and `34_rls_policy_closure.sql` cover additional RLS closure work.

These files establish that meaningful remediation exists in source. They do not prove which definitions or grants are currently active in production.

## 2. Static analyzer limitations identified

The checked-in `scripts/security_inventory.py` uses textual regular expressions:
- Its caller-guard patterns recognise `get_current_staff()`, `auth.uid()`, `is_platform_admin()`, staff-table references, JWT references and token references, but do not recognise the later helper contracts `is_business_member()`, `has_business_role()` or `assert_business_access()`.
- A textual match does not prove that the check is bound to the correct business parameter, that it is fail-closed, or that the caller's role is appropriate.
- Grant and revoke statements are aggregated by function name rather than exact function signature.
- The script does not calculate effective privileges from the live PostgreSQL catalogs, including PUBLIC grants, default privileges, role inheritance and the final order of GRANT/REVOKE operations.
- Its output does not embed the exact source commit, migration-file set hash or generation timestamp.

Therefore the generated report can contain both stale findings and false positives, while also failing to establish whether effective privileges are correct. It should remain a useful triage index, not an authoritative authorization verdict.


### 2.1 Analyzer correction committed (execution pending)

The analyzer was updated in source to:
- recognise `is_business_member(...)`, `has_business_role(...)` and `assert_business_access(...)` only when the helper receives the RPC's declared `business_id` or `p_business_id` parameter;
- stop treating an arbitrary occurrence of the word `token` as a caller-authorization guard; token-based public contracts must be individually justified rather than accepted by a generic substring match;
- normalise common PostgreSQL argument declarations to their argument types so a function definition and its GRANT/REVOKE signature can be matched;
- keep GRANT and REVOKE role sets separate and keyed by function name plus normalised argument signature; and
- display both grants and revokes in the generated SECURITY DEFINER inventory.

Added `tests/security/test_security_inventory.py` with regression cases for matching and mismatched tenant arguments, absent business parameters, parameter-name normalisation and overloaded privilege separation. The tests are wired into `scripts/verify-local-ci.sh` and a dedicated GitHub Actions job in `.github/workflows/ci.yml`; the compliance branch pattern was added to the workflow push trigger.

**Verification boundary:** the changed source files were fetched back from the branch and their contents checked. The Python tests and inventory regeneration have not yet been run. The helper recognition and type normalisation are still static heuristics; they do not prove fail-closed behavior or PostgreSQL's effective privileges. The privilege parser handles nested type parentheses and a limited set of common argument types; custom/domain types and uncommon signatures still require coverage against the repository's actual migration corpus before relying on generated totals.

## 3. Representative final-source checks

The following final-source contracts were inspected in the role-authorization closure migration:
- `can_approve(p_business_id, p_staff_id, ...)`: requires business membership and limits an ordinary member to inspecting their own staff authority; owner/admin may inspect staff authority within their business.
- `cancel_subscription(p_business_id, ...)`: requires owner/admin business role.
- `create_invite(..., p_business_id, ...)`: requires owner/admin/manager and separately verifies the inviter's membership/role.
- `blocked_work(p_business_id)`: the tenant-guard closure requires business membership.

The checked-in `32_tenant_rpc_authorization.sql` suite covers tenant membership and internal-only grants, but the inspected runner had no focused suite for these role-level distinctions.

## 4. New regression coverage

Added `tests/database/45_rpc_role_authorization.sql` and wired it into `scripts/verify-local-ci.sh`.

The suite uses synthetic users and two unrelated businesses to test:
1. ordinary member can inspect their own approval authority;
2. ordinary member cannot inspect another staff member's authority;
3. owner can inspect staff authority within their business;
4. owner cannot inspect a sibling business's authority;
5. ordinary member cannot cancel the business subscription;
6. owner can invoke the cancellation RPC (the transaction is rolled back);
7. ordinary member cannot create a staff invitation;
8. a denied invitation attempt leaves no invitation row.

**Execution status:** source file and runner wiring are committed, but the suite has not been executed in this assessment. Do not report it as passing until the local database gate or hosted CI provides a result for the exact commit.

## 5. Required next engineering actions

1. Re-run `scripts/security_inventory.py` at the exact candidate SHA after all migrations are present.
2. Execute the new analyzer regression suite and inspect failures; expand helper coverage only for confirmed canonical authorization contracts.
3. Complete signature/provenance handling for uncommon PostgreSQL argument types and distinguish static guard signals from verified effective ACLs.
4. Query `pg_proc`, `pg_roles`, `pg_auth_members`, `information_schema.routine_privileges`, default-privilege catalogs and relevant schema/table grants from a read-only production connection or sanitized catalog export.
5. Reconcile every remaining flagged function with the latest definition, overload, grants, caller path and authorization requirement.
6. Execute database suites 32–45 against a disposable, fully migrated database; retain exact-SHA logs and negative-control results.
7. Only then update the risk register and evidence register with dated results.

## 6. Assurance boundary

No production database was modified. No live grants were queried. No production RPC behavior was exercised. No certification or compliance conclusion is made by this reconciliation.
