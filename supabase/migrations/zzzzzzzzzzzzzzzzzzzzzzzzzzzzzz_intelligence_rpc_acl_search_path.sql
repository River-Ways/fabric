-- Final hardening for canonical, tenant-guarded Intelligence RPCs.
-- This file sorts after the existing 25-z tenant closure and 998 grant repair.
-- It does not redefine function bodies. The final tenant closure injects
-- assert_business_access(); this migration closes default-PUBLIC execution and
-- pins name resolution after those final function definitions.
DO $$
DECLARE
  sig TEXT;
  signatures TEXT[] := ARRAY[
    'public.capacity_intelligence(uuid)',
    'public.process_bottleneck_intelligence(uuid)',
    'public.risk_anomaly_intelligence(uuid)',
    'public.revenue_forecast(uuid,integer)',
    'public.early_warnings(uuid)',
    'public.opportunity_intelligence(uuid)',
    'public.strategic_alignment(uuid)',
    'public.sales_performance_intelligence(uuid)',
    'public.cashflow_forecast_intelligence(uuid,integer)',
    'public.salary_affordability(uuid)',
    'public.compensation_review_recommendation(uuid,uuid)'
  ];
BEGIN
  FOREACH sig IN ARRAY signatures LOOP
    IF to_regprocedure(sig) IS NOT NULL THEN
      EXECUTE format(
        'ALTER FUNCTION %s SET search_path TO pg_catalog, public, extensions, auth, storage, pg_temp',
        sig
      );
      EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC', sig);
      EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM anon', sig);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', sig);
    END IF;
  END LOOP;
END $$;

-- Fail the migration if a targeted function is missing its pinned path or
-- anonymous execution remains possible after all blanket grants have run.
DO $$
DECLARE
  sig TEXT;
  signatures TEXT[] := ARRAY[
    'public.capacity_intelligence(uuid)',
    'public.process_bottleneck_intelligence(uuid)',
    'public.risk_anomaly_intelligence(uuid)',
    'public.revenue_forecast(uuid,integer)',
    'public.early_warnings(uuid)',
    'public.opportunity_intelligence(uuid)',
    'public.strategic_alignment(uuid)',
    'public.sales_performance_intelligence(uuid)',
    'public.cashflow_forecast_intelligence(uuid,integer)',
    'public.salary_affordability(uuid)',
    'public.compensation_review_recommendation(uuid,uuid)'
  ];
  fn_oid OID;
  fn_config TEXT[];
BEGIN
  FOREACH sig IN ARRAY signatures LOOP
    fn_oid := to_regprocedure(sig);
    IF fn_oid IS NULL THEN
      RAISE EXCEPTION 'Intelligence RPC missing from final schema: %', sig;
    END IF;
    IF has_function_privilege('anon', fn_oid, 'EXECUTE') THEN
      RAISE EXCEPTION 'Anonymous EXECUTE remains on Intelligence RPC: %', sig;
    END IF;
    IF NOT has_function_privilege('authenticated', fn_oid, 'EXECUTE') THEN
      RAISE EXCEPTION 'Authenticated EXECUTE missing on Intelligence RPC: %', sig;
    END IF;
    SELECT proconfig INTO fn_config FROM pg_proc WHERE oid = fn_oid;
    IF NOT EXISTS (
      SELECT 1 FROM unnest(COALESCE(fn_config, ARRAY[]::TEXT[])) cfg
      WHERE cfg LIKE 'search_path=pg_catalog, public, extensions, auth, storage, pg_temp'
    ) THEN
      RAISE EXCEPTION 'Pinned search_path missing on Intelligence RPC: %', sig;
    END IF;
  END LOOP;
END $$;
