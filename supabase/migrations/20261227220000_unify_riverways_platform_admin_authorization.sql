-- Unify River Ways platform-surface authorization.
--
-- The consolidated River Ways Administration Centre is the single platform
-- operator surface. Its server-side authority is is_riverways_admin(), backed
-- by riverways_admins (RLS-denied; service-role managed). Customer/business
-- roles and the legacy platform_admins allowlist must not grant access.
--
-- Keep is_platform_admin() intact for unrelated legacy governance functions.
-- Only the Builder and Platform Operations RPC entry points are switched.
-- This is forward-only and fails closed if the expected RPC set is incomplete.

DO $$
DECLARE
  r record;
  v_definition text;
  v_updated integer := 0;
  v_expected constant text[] := ARRAY[
    'builder_dashboard',
    'platform_ops',
    'resolve_platform_error',
    'update_platform_incident',
    'investigate_business_incident',
    'list_platform_oncall',
    'upsert_platform_oncall',
    'delete_platform_oncall',
    'list_platform_thresholds',
    'update_platform_threshold'
  ];
BEGIN
  FOR r IN
    SELECT p.oid, p.proname
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = ANY(v_expected)
      AND p.prokind = 'f'
  LOOP
    v_definition := pg_get_functiondef(r.oid);

    IF position('is_platform_admin()' IN v_definition) > 0 THEN
      v_definition := replace(
        v_definition,
        'is_platform_admin()',
        'is_riverways_admin()'
      );
      EXECUTE v_definition;
      v_updated := v_updated + 1;
    END IF;
  END LOOP;

  IF v_updated <> cardinality(v_expected) THEN
    RAISE EXCEPTION
      'River Ways admin authorization reconciliation incomplete: updated % of % expected RPCs',
      v_updated, cardinality(v_expected);
  END IF;
END;
$$;

-- Restore the real aggregate payload. The September production-reconciliation
-- migration left a minimal authorization-only stub, which made Product Insights
-- appear empty even when authorized. Keep the established aggregate-only data
-- contract and switch its gate to the River Ways administrator authority.
CREATE OR REPLACE FUNCTION public.builder_dashboard()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_out JSONB;
BEGIN
  IF NOT public.is_riverways_admin() THEN
    RETURN jsonb_build_object(
      'authorized', false,
      'onboarding_conversion', NULL,
      'cross_business_adoption', '[]'::JSONB,
      'sector_module_usage', '[]'::JSONB,
      'data_scope', 'aggregate_only_no_business_pii'
    );
  END IF;

  SELECT jsonb_build_object(
    'authorized', true,
    'onboarding_conversion', (
      SELECT jsonb_build_object(
        'total_authenticated', oc.total_authenticated,
        'total_completed', oc.total_completed,
        'total_abandoned', oc.total_abandoned,
        'conversion_rate', oc.conversion_rate,
        'median_steps_reached', oc.median_steps_reached,
        'avg_duration_seconds', oc.avg_duration_seconds
      )
      FROM public.onboarding_conversion() oc
      LIMIT 1
    ),
    'cross_business_adoption', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'module_key', cba.module_key,
        'businesses_touching', cba.businesses_touching,
        'total_events', cba.total_events
      ) ORDER BY cba.businesses_touching DESC NULLS LAST)
      FROM public.usage_cross_business_adoption() cba
    ), '[]'::JSONB),
    'sector_module_usage', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'industry', smu.industry,
        'module_key', smu.module_key,
        'businesses_selecting', smu.businesses_selecting,
        'businesses_using', smu.businesses_using,
        'adoption_rate', smu.adoption_rate
      ) ORDER BY smu.industry, smu.adoption_rate DESC NULLS LAST)
      FROM public.sector_module_usage() smu
    ), '[]'::JSONB),
    'data_scope', 'aggregate_only_no_business_pii'
  ) INTO v_out;

  RETURN v_out;
END;
$$;

GRANT EXECUTE ON FUNCTION public.builder_dashboard() TO authenticated;

COMMENT ON FUNCTION public.builder_dashboard() IS
  'River Ways Product Insights aggregator. Gated by is_riverways_admin() from the River Ways admin allowlist; business roles and platform_admins membership do not grant access. Aggregate-only; no business PII.';
COMMENT ON FUNCTION public.platform_ops() IS
  'River Ways Platform Operations aggregator. Gated by is_riverways_admin() from the River Ways admin allowlist. Aggregate + structural only; tenant drill-down is a separate audit-logged action.';
COMMENT ON FUNCTION public.resolve_platform_error(uuid, text) IS
  'River Ways Platform Operations mutation. Gated by is_riverways_admin().';
COMMENT ON FUNCTION public.update_platform_incident(uuid, text, text, text) IS
  'River Ways Platform Operations mutation. Gated by is_riverways_admin().';
COMMENT ON FUNCTION public.investigate_business_incident(uuid, uuid, text, text[]) IS
  'River Ways Platform Operations tenant drill-down. Gated by is_riverways_admin() and audit-logged.';
COMMENT ON FUNCTION public.list_platform_oncall() IS
  'River Ways Platform Operations on-call roster reader. Gated by is_riverways_admin().';
COMMENT ON FUNCTION public.upsert_platform_oncall(uuid, text, text, text, text, boolean) IS
  'River Ways Platform Operations on-call roster writer. Gated by is_riverways_admin().';
COMMENT ON FUNCTION public.delete_platform_oncall(uuid) IS
  'River Ways Platform Operations on-call roster deletion. Gated by is_riverways_admin().';
COMMENT ON FUNCTION public.list_platform_thresholds() IS
  'River Ways Platform Operations threshold reader. Gated by is_riverways_admin().';
COMMENT ON FUNCTION public.update_platform_threshold(text, numeric, numeric, boolean) IS
  'River Ways Platform Operations threshold writer. Gated by is_riverways_admin().';
