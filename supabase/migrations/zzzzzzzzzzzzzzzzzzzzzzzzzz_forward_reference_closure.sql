-- ============================================
-- RLS FORWARD-REFERENCE CLOSURE
-- ============================================
-- Migrations 072 (rls_backfill_cross_tenant_tables) and 078
-- (enable_rls_unprotected_tables) attach tenant policies to 22 tables that are
-- created LATER in the chain (20260101000004_gap_fill_modules, 999_security_fixes).
-- Each of their DO blocks catches `undefined_table` and RAISES NOTICE, so on a
-- single application the table does not exist yet and the policy is silently
-- skipped. It only lands on the SECOND application, once the table is present.
--
-- Measured on a fresh postgres:15, comparing the policy set after pass A with the
-- set after pass B: 22 policies appear ONLY on the second pass, across 12 tables:
--
--   action_reversals, decision_log, legal_cases, legal_contracts,
--   legal_obligations, organizational_memory, poll_votes, polls,
--   purchase_requests, reality_gaps, rfqs, security_audit_log
--
-- This is not cosmetic drift. On a single application those tables carry no
-- business-scoped policy, and a replay "fixes" it -- so the migration chain does
-- not converge, and a deployment that applies once is not in the state the chain
-- claims. This file re-asserts exactly those 22 policies, after every table
-- exists, so the first application reaches the same state as the second.
--
-- Definitions are copied verbatim from 072/078 so the converged state is
-- identical to the replayed one; the only change is that the table-existence
-- check is now a guard rather than an assumption.
--
-- Idempotent: DROP POLICY IF EXISTS then CREATE, and the whole body is skipped
-- when the table is absent (a table may legitimately not exist in a partial
-- chain, and that must not abort the migration).
-- ============================================

\set ON_ERROR_STOP on

do $rls_closure$
declare
  -- (table, policy, command, qual, with_check)
  -- with_check NULL means "no WITH CHECK clause" (SELECT policies).
  specs constant text[][] := array[
    ['polls','polls business read','SELECT','business_id IN (SELECT business_id FROM get_current_staff())',null],
    ['polls','polls business write','ALL','business_id IN (SELECT business_id FROM get_current_staff())','business_id IN (SELECT business_id FROM get_current_staff())'],
    ['poll_votes','poll_votes business read','SELECT','business_id IN (SELECT business_id FROM get_current_staff())',null],
    ['poll_votes','poll_votes business write','ALL','business_id IN (SELECT business_id FROM get_current_staff())','business_id IN (SELECT business_id FROM get_current_staff())'],
    ['legal_cases','legal_cases business read','SELECT','business_id IN (SELECT business_id FROM get_current_staff())',null],
    ['legal_cases','legal_cases business write','ALL','business_id IN (SELECT business_id FROM get_current_staff())','business_id IN (SELECT business_id FROM get_current_staff())'],
    ['legal_contracts','legal_contracts business read','SELECT','business_id IN (SELECT business_id FROM get_current_staff())',null],
    ['legal_contracts','legal_contracts business write','ALL','business_id IN (SELECT business_id FROM get_current_staff())','business_id IN (SELECT business_id FROM get_current_staff())'],
    ['legal_obligations','legal_obligations business read','SELECT','business_id IN (SELECT business_id FROM get_current_staff())',null],
    ['legal_obligations','legal_obligations business write','ALL','business_id IN (SELECT business_id FROM get_current_staff())','business_id IN (SELECT business_id FROM get_current_staff())'],
    ['decision_log','decision_log business read','SELECT','business_id IN (SELECT business_id FROM get_current_staff())',null],
    ['decision_log','decision_log business write','ALL','business_id IN (SELECT business_id FROM get_current_staff())','business_id IN (SELECT business_id FROM get_current_staff())'],
    ['organizational_memory','organizational_memory business read','SELECT','business_id IN (SELECT business_id FROM get_current_staff())',null],
    ['organizational_memory','organizational_memory business write','ALL','business_id IN (SELECT business_id FROM get_current_staff())','business_id IN (SELECT business_id FROM get_current_staff())'],
    ['purchase_requests','purchase_requests business read','SELECT','business_id IN (SELECT business_id FROM get_current_staff())',null],
    ['purchase_requests','purchase_requests business write','ALL','business_id IN (SELECT business_id FROM get_current_staff())','business_id IN (SELECT business_id FROM get_current_staff())'],
    ['rfqs','rfqs business read','SELECT','business_id IN (SELECT business_id FROM get_current_staff())',null],
    ['rfqs','rfqs business write','ALL','business_id IN (SELECT business_id FROM get_current_staff())','business_id IN (SELECT business_id FROM get_current_staff())'],
    ['reality_gaps','reality_gaps business read','SELECT','business_id IN (SELECT business_id FROM get_current_staff())',null],
    ['reality_gaps','reality_gaps business write','ALL','business_id IN (SELECT business_id FROM get_current_staff())','business_id IN (SELECT business_id FROM get_current_staff())'],
    -- 078: action_reversals compares business_id directly rather than IN (...)
    ['action_reversals','action_reversals_business','ALL','business_id = (SELECT business_id FROM get_current_staff())','business_id = (SELECT business_id FROM get_current_staff())'],
    -- 078: security_audit_log.business_id is nullable (platform events have no
    -- business), so NULL rows stay readable. SELECT only -- writes go through
    -- service_role / triggers, never a client INSERT/UPDATE policy.
    ['security_audit_log','security_audit_log_business_read','SELECT','business_id IS NULL OR business_id = (SELECT business_id FROM get_current_staff())',null]
  ];
  spec text[];
  stmt text;
  applied int := 0;
  skipped int := 0;
begin
  foreach spec slice 1 in array specs loop
    if not exists (
      select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
       where n.nspname = 'public' and c.relname = spec[1] and c.relkind = 'r'
    ) then
      skipped := skipped + 1;
      continue;
    end if;

    execute format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', spec[1]);
    execute format('DROP POLICY IF EXISTS %I ON public.%I', spec[2], spec[1]);

    stmt := format('CREATE POLICY %I ON public.%I FOR %s USING (%s)',
                   spec[2], spec[1], spec[3], spec[4]);
    if spec[5] is not null then
      stmt := stmt || format(' WITH CHECK (%s)', spec[5]);
    end if;
    execute stmt;
    applied := applied + 1;
  end loop;

  raise notice 'rls forward-reference closure: % policies applied, % tables skipped', applied, skipped;
end $rls_closure$;

-- ============================================
-- PART 2: column and trigger forward references
-- ============================================
-- Same defect class as part 1. 998_create_all_missing_tables.sql sorts last
-- (non-numeric prefix), so any migration with a lower sort key that targets a
-- table 998 creates finds nothing on the first application and silently skips.
-- Measured on a fresh postgres:15, comparing pass A with pass B:
--
--   inventory_categories.color / .description / .icon  (added by
--     20261008200500_shadowed_column_repair.sql, guarded by to_regclass)
--   inventory.evt_inventory_low_inv trigger (added by
--     109_event_catalog_completion_and_repairs.sql, guarded by
--     information_schema.tables)
--
-- Both appear only on the second pass, so the first application leaves the
-- inventory low-stock event unwired and the category colour/description/icon
-- columns missing. Re-asserted here, after every table exists.
--
-- inventory_categories is created by 998 WITHOUT these columns, so ADD COLUMN
-- is a genuine addition, not a re-statement. The trigger is dropped and
-- recreated so the definition converges to one identical form.
-- ============================================

do $fwdref_part2$
begin
  if to_regclass('public.inventory_categories') is not null then
    alter table public.inventory_categories add column if not exists color text;
    alter table public.inventory_categories add column if not exists description text;
    alter table public.inventory_categories add column if not exists icon text;
  end if;

  if to_regclass('public.inventory') is not null then
    execute 'DROP TRIGGER IF EXISTS evt_inventory_low_inv ON public.inventory';
    begin
      execute 'CREATE TRIGGER evt_inventory_low_inv '
              'AFTER INSERT OR UPDATE OF quantity, reorder_level ON public.inventory '
              'FOR EACH ROW EXECUTE FUNCTION emit_inventory_low()';
    exception when duplicate_object then null;
    end;
  end if;
end $fwdref_part2$;
