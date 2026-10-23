# CL-12 — Resolution of 13 policy-less missing tables

**Source-only review, 2026-10-23. No production write, no approval/release.**  
Project: `kgsgqvatyleetyquffya`. Base: PR #594, `a363287574c45beaeae7f923ddb9fae15310acdb`.  
Input: owner-reported extraction analysis (41 missing tables, 13 enabled-RLS/no-own-policy original declarations, 24 source migrations with 23 replay hazards). Independent verification: 13 absent live via `to_regclass`, source declarations, exact approved 30-file list, catalog RPC checks and repository call-site search.

## Headline: "RLS enabled with zero policies" is an access outcome, NOT automatically a defect

No policy means default deny for ordinary, non-bypass client queries. It is **correct by design** for server-side/internal tables, but is **broken** for a table that needs direct client access. Do not make all thirteen `TO authenticated USING (true)`, and do not run this verification as postgres only. Privilege gates (`GRANT` / schema USAGE), RLS policies, row-level acceptance and SECURITY DEFINER behavior must all be assessed. A table existing is not proof the feature works.

### Provenance-based resolution matrix

| Table | Canonical definer | Direct browser/Edge reference | Policy source | Disposition |
|---|---|---|---|---|
| `asset_assignments` | `039_operations_backbone.sql` | None in source/ledger | None found | **INTENTIONALLY DENY-ALL**; inactive asset-assignment model; no client policy at launch |
| `asset_depreciation` | `039_operations_backbone.sql` | None | None found | **INTENTIONALLY DENY-ALL**; depreciation ledger not proven wired |
| `booking_conflicts` | `039_operations_backbone.sql` | None | None found | **INTENTIONALLY DENY-ALL**; if booking conflict computation is activated, verify server actor/owner first |
| `budget_allocations` | `039_operations_backbone.sql` | None | None found | **INTENTIONALLY DENY-ALL**; no direct budget allocation UI path |
| `budget_transactions` | `039_operations_backbone.sql` | None direct | None found | **INTENTIONALLY DENY-ALL to clients**; backend/RPC references exist in `zz_rpc_role_authorization_closure.sql` and `20260101000006_applied_intelligence.sql`, so inspect server-side function privilege/owner and realistic budget-consumption queries before future activation |
| `email_variables` | `039_operations_backbone.sql` | None | None found | **INTENTIONALLY DENY-ALL**; future template variable management requires separate review |
| `leave_request_history` | `039_operations_backbone.sql` | None | None found | **INTENTIONALLY DENY-ALL**; add audited staff/HR path only when demonstrated |
| `resource_availability` | `039_operations_backbone.sql` | None | None found | **INTENTIONALLY DENY-ALL**; future scheduler reads cannot be inferred |
| `email_bounces` | `040_payments_email_whatsapp.sql` | None | None found | **INTENTIONALLY DENY-ALL**; email provider event ownership and service ingestion need independent design |
| `inventory_categories` | `998_create_all_missing_tables.sql` | None | None found | **INTENTIONALLY DENY-ALL**; forward-repair defining statement only; NEVER replay `998` wholesale because it blanket-grants all-table CRUD and all-function EXECUTE |
| `ticket_comments` | `998_create_all_missing_tables.sql` | None | None found | **INTENTIONALLY DENY-ALL**; `docs/domains/COMMUNICATION_AND_COLLABORATION.md` already calls it a dead table, not a leak |
| `feature_adoption` | `037_analytics_events_system.sql` | Admin analytics intent documented; direct current-client use needs E2E verification | `zzzzzzzzzzzzzzzzzzzzzzzz_rls_policy_closure.sql`: `feature_adoption_select_admin` | **REQUIRES ADMIN SELECT POLICY**. The policy closure is **not included** in the 30-file reviewed plan. Its `public.has_business_role(business_id, ['owner','admin'])` dependency is **absent live**, so naively replaying the policy closure or wide `zz_rpc_role_authorization_closure.sql` is unsafe. Use a narrower, reviewed membership predicate/guard preserving active staff, then perform an authenticated seeded positive/negative test |
| `platform_error_ingest_limits` | `20261014152000_platform_error_ingest_reconciliation.sql` | Indirectly via `log_platform_error`, no direct table access | Deliberate `REVOKE ALL ... FROM PUBLIC, anon, authenticated`; no policy | **SERVICE/SECURITY-DEFINER-ONLY**, browser grants remain absent, RLS stays enabled with no policies. This 20261014152000 migration is also absent from the 30-file set and must be integrated *atomically* with the newer `log_platform_error` body and its authorization/abuse throttles. The **current live body is older** and does NOT yet use this table, so the table's absence alone has not broken live error recording |

### Evidence boundaries

1. `docs/IN_APP_CAPABILITY_GAP_LEDGER.md`, “Residual: tables that are intentionally deny-all”, independently inventories eleven of these names among 14 no-client/no-Edge-use tables and warns against broad client policies.
2. `docs/domains/COMMUNICATION_AND_COLLABORATION.md` independently calls `ticket_comments` dead, not leaking.
3. `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzz_rls_policy_closure.sql` supplies `feature_adoption_select_admin`, no client write policy. `tests/database/34_rls_policy_closure.sql` has structural verification, but this closure is not in the current 30-file set.
4. `supabase/migrations/20261014152000_platform_error_ingest_reconciliation.sql` creates `platform_error_ingest_limits`, revokes direct browser grants, and changes the `log_platform_error` SECURITY DEFINER body to rate-limit reporters. Live `pg_get_functiondef(log_platform_error)` still shows an older body that does not reference the missing table.
5. `supabase/contract/production_contract.json` marks **all 13** `frontend_referenced=false`. This reflects direct manifest reference detection, not proof that none is read indirectly via an RPC. The independent GitHub source search identified `budget_transactions` in two RPC files. Thus “no current client surface” is evidence-based but not absolute proof of no future/indirect consumer.
6. Live `has_business_role()` is absent; `get_current_staff()` exists. Any new admin-policy path must be tenant-scoped, role-sensitive, active-membership-checked, and tested against RLS recursion/SECURITY DEFINER bypass in the ACL-faithful PG17 clone. Do not copy role helpers blindly.

### Package consequences — precise

- **Do not remove the eleven intentionally deny-all tables from the canonical *schema* requirement just because they are inaccessible to clients.** They are still declared in the contract and required for 100/100 structural convergence, unless an explicit, reviewed schema-model deprecation excludes them. A deny-all table can be correct, not “broken”.
- **Do not add generic client RLS policies to those eleven** to satisfy a policy-count lint. For any new public table, ensure schema RLS is enabled, privileged service-only callers are correctly scoped, and no accidental default table grants bypass the intent.
- For `feature_adoption`, extract the tightly scoped admin read policy after the table is created and after the authorization helper is proven. **Do not** wholesale replay `zzzzzzzzzzzzzzzzzzzzzzzz_rls_policy_closure.sql`, because it also modifies approval policies and sets `unified_maintenance.security_invoker`. Rehearse the exact selected SQL and validate the non-admin/cross-tenant denial with **seeded rows under `SET ROLE authenticated`**, not a superuser-only catalog count.
- For `platform_error_ingest_limits`, integrate the table, revokes, and approved `log_platform_error` guard in one atomic migration. Preserve the existing behavior that error-reporting failures do not interrupt customer requests, but verify that an eligible frontend event is persisted (and over-limit writes are not).
- New `tests/database/40_cl12_table_rls_intent.sql` is a **post-apply, source-only draft structural assertion** requiring all thirteen tables, RLS, expected policy-count buckets and no browser CRUD on server-only tables. It is **not** a replacement for real seeded role-scoped execution or a migration authorization.
- Verify the final exact source/branch and SHA-256 manifest, ACL-equivalent PostGIS PG17 populated rollback rehearsal, all missing/signature/column checks and CL-21 isolated backup restore before any production apply.

**CL-12 OPEN P0 · CL-21 OPEN P1 · PAID ADS NO-GO.**
