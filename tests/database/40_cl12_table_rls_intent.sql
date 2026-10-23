-- CL-12 post-apply acceptance gate for 13 formerly absent tables.
-- RUN ONLY ON AN ISOLATED, ACL-FAITHFUL, POPULATED PG17 REPLICA.
-- Does not create or modify any production data, object, role or policy.
-- Does not prove successful authenticated operations by itself: follow with
-- seeded, non-superuser own-tenant and cross-tenant permission/feature tests.
--
-- Expected model:
--   11 intentionally deny-all for browser roles (existing domain ledger)
--   feature_adoption: at least one admin SELECT policy; no client write policy
--   platform_error_ingest_limits: no policies and no browser table grants

DO $cl12$
DECLARE
  spec record;
  v_oid oid;
  v_rls boolean;
  v_policy_count integer;
  v_sel_count integer;
  v_write_count integer;
  role_name text;
  privilege_name text;
BEGIN
  FOR spec IN
    SELECT * FROM (VALUES
      ('asset_assignments', 'client_deny_all'),
      ('asset_depreciation', 'client_deny_all'),
      ('booking_conflicts', 'client_deny_all'),
      ('budget_allocations', 'client_deny_all'),
      ('budget_transactions', 'client_deny_all'),
      ('email_variables', 'client_deny_all'),
      ('leave_request_history', 'client_deny_all'),
      ('resource_availability', 'client_deny_all'),
      ('email_bounces', 'client_deny_all'),
      ('inventory_categories', 'client_deny_all'),
      ('ticket_comments', 'client_deny_all'),
      ('feature_adoption', 'admin_select'),
      ('platform_error_ingest_limits', 'server_only')
    ) AS x(name, classification)
  LOOP
    SELECT c.oid, c.relrowsecurity INTO v_oid, v_rls
      FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
      WHERE n.nspname='public' AND c.relname=spec.name AND c.relkind='r';

    IF v_oid IS NULL THEN
      RAISE EXCEPTION 'CL-12 missing required table %',spec.name;
    END IF;
    IF v_rls IS DISTINCT FROM true THEN
      RAISE EXCEPTION 'CL-12 RLS not enabled on %',spec.name;
    END IF;

    SELECT COUNT(*),COUNT(*) FILTER(WHERE cmd IN ('SELECT','ALL')),
           COUNT(*) FILTER(WHERE cmd IN ('INSERT','UPDATE','DELETE','ALL'))
      INTO v_policy_count,v_sel_count,v_write_count
      FROM pg_policies WHERE schemaname='public' AND tablename=spec.name;

    IF spec.classification = 'admin_select' THEN
      IF v_sel_count < 1 THEN
        RAISE EXCEPTION 'CL-12 missing admin SELECT policy for %',spec.name;
      END IF;
      IF v_write_count <> 0 THEN
        RAISE EXCEPTION 'CL-12 unexpected browser write policy on %',spec.name;
      END IF;
    ELSIF v_policy_count <> 0 THEN
      RAISE EXCEPTION 'CL-12 unexpected browser-access policy on restricted %: %',
        spec.name,v_policy_count;
    END IF;

    IF spec.classification IN ('client_deny_all','server_only') THEN
      FOREACH role_name IN ARRAY ARRAY['anon','authenticated'] LOOP
        FOREACH privilege_name IN ARRAY ARRAY['SELECT','INSERT','UPDATE','DELETE'] LOOP
          IF has_table_privilege(role_name,v_oid,privilege_name) THEN
            RAISE EXCEPTION
              'CL-12 unexpected direct % privilege on restricted % to %',
              privilege_name,spec.name,role_name;
          END IF;
        END LOOP;
      END LOOP;
    END IF;
  END LOOP;

  IF to_regprocedure('public.log_platform_error(text,text,text,text,uuid,text,uuid)') IS NULL THEN
    RAISE EXCEPTION 'CL-12 log_platform_error missing';
  END IF;
  -- The source-only check intentionally cannot prove that log_platform_error
  -- calls platform_error_ingest_limits correctly or writes authorized events.
  RAISE NOTICE 'CL-12 structural restricted-table RLS intent checks PASSED';
END $cl12$;
