-- Forward reconciliation for the River Ways control-plane identity boundary.
-- Preserves the UUID signature and default argument used by PostgREST and RLS,
-- while preventing authenticated cross-user membership probes.
-- Also restores the protected aggregate dependency and aligns Builder Dashboard
-- with the canonical platform.riverways_admins roster.
--
-- ORDERING: 26 leading z characters place this migration after 998_create_all_missing_tables.sql
-- and after every existing z-prefixed migration in this repository, including
-- zzzzzzzzzz_reconcile_998_blanket_function_grant.sql. This final reconciliation
-- reasserts the protected aggregate ACL after the broad 998 grants.

-- The canonical roster was introduced in the live migration ledger, but its
-- original source migration is absent from this repository snapshot. Recreate
-- its verified shape idempotently so a clean migration replay has the same
-- server-side identity source as the live project.
CREATE SCHEMA IF NOT EXISTS platform;

CREATE TABLE IF NOT EXISTS platform.riverways_admins (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  active boolean NOT NULL DEFAULT true,
  mfa_required boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE platform.riverways_admins ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS riverways_admin_self_read ON platform.riverways_admins;
CREATE POLICY riverways_admin_self_read
  ON platform.riverways_admins
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() AND active = true);

REVOKE ALL ON TABLE platform.riverways_admins FROM PUBLIC, anon, authenticated;

-- The clean migration chain still contains the original zero-argument function.
-- Remove it (without CASCADE) before restoring the live UUID signature with its
-- auth.uid() default. Existing RLS policies depend on the UUID signature, not
-- the legacy zero-argument function. Do not create overloads: Supabase's API
-- does not reliably support overloaded function names.
DROP FUNCTION IF EXISTS public.is_riverways_admin();

CREATE OR REPLACE FUNCTION public.is_riverways_admin(p_user_id uuid DEFAULT auth.uid())
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT
    (COALESCE(auth.role() = 'service_role', false) OR (auth.uid() IS NOT NULL AND (p_user_id IS NULL OR p_user_id = auth.uid())))
    AND EXISTS (
      SELECT 1
      FROM platform.riverways_admins AS a
      WHERE a.user_id = COALESCE(p_user_id, auth.uid())
        AND a.active = true
    );
$function$;

REVOKE ALL ON FUNCTION public.is_riverways_admin(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.is_riverways_admin(uuid) FROM anon;
GRANT EXECUTE ON FUNCTION public.is_riverways_admin(uuid) TO authenticated, service_role;

-- 2. Restore the aggregate dependency on databases where the live function is
--    absent. It returns counts by module only: no business identifiers or rows.
CREATE OR REPLACE FUNCTION public.usage_cross_business_adoption()
RETURNS TABLE (
  module_key text,
  businesses_touching integer,
  total_events bigint
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT
    ue.module_key,
    COUNT(DISTINCT ue.business_id)::integer AS businesses_touching,
    COUNT(*)::bigint AS total_events
  FROM public.usage_events AS ue
  WHERE ue.occurred_at >= NOW() - INTERVAL '30 days'
  GROUP BY ue.module_key
  ORDER BY businesses_touching DESC;
$function$;

REVOKE ALL ON FUNCTION public.usage_cross_business_adoption() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.usage_cross_business_adoption() FROM anon;
REVOKE ALL ON FUNCTION public.usage_cross_business_adoption() FROM authenticated;
GRANT EXECUTE ON FUNCTION public.usage_cross_business_adoption() TO service_role;

-- 3. Builder Dashboard belongs to River Ways operators. Keep the existing
--    aggregate-only payload contract and authorize exclusively via the
--    canonical River Ways roster.
CREATE OR REPLACE FUNCTION public.builder_dashboard()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_out jsonb;
BEGIN
  IF NOT public.is_riverways_admin() THEN
    RETURN jsonb_build_object(
      'authorized', false,
      'onboarding_conversion', NULL,
      'cross_business_adoption', '[]'::jsonb,
      'sector_module_usage', '[]'::jsonb,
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
      FROM public.onboarding_conversion() AS oc
      LIMIT 1
    ),
    'cross_business_adoption', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'module_key', cba.module_key,
        'businesses_touching', cba.businesses_touching,
        'total_events', cba.total_events
      ) ORDER BY cba.businesses_touching DESC NULLS LAST)
      FROM public.usage_cross_business_adoption() AS cba
    ), '[]'::jsonb),
    'sector_module_usage', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'industry', smu.industry,
        'module_key', smu.module_key,
        'businesses_selecting', smu.businesses_selecting,
        'businesses_using', smu.businesses_using,
        'adoption_rate', smu.adoption_rate
      ) ORDER BY smu.industry, smu.adoption_rate DESC NULLS LAST)
      FROM public.sector_module_usage() AS smu
    ), '[]'::jsonb),
    'data_scope', 'aggregate_only_no_business_pii'
  ) INTO v_out;

  RETURN v_out;
END;
$function$;

REVOKE ALL ON FUNCTION public.builder_dashboard() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.builder_dashboard() FROM anon;
GRANT EXECUTE ON FUNCTION public.builder_dashboard() TO authenticated;

COMMENT ON FUNCTION public.is_riverways_admin(uuid) IS
  'Self-scoped River Ways admin membership check. Authenticated callers can check only their own UUID; service_role may check an explicit UUID. Authenticated callers without a subject cannot probe another UUID. Default auth.uid() preserves no-argument PostgREST RPC compatibility and UUID signature preserves RLS policy compatibility.';
COMMENT ON FUNCTION public.usage_cross_business_adoption() IS
  'Service-role-only aggregate of 30-day module usage across businesses; returns counts only and no business identifiers.';
COMMENT ON FUNCTION public.builder_dashboard() IS
  'River Ways operator dashboard. Gated by the canonical platform.riverways_admins roster and returns aggregate-only metrics without business PII.';

-- Refresh PostgREST's RPC catalog after replacing the membership signature.
NOTIFY pgrst, 'reload schema';
