-- Canonical definition of a marketing metric that existed only in the live
-- database.
--
-- `platform_admin_lead_source_breakdown(int)` was created directly in
-- production and never committed, so the repository could not recreate it and
-- no gate could see it. Its behaviour is preserved exactly: a per-source count
-- of enquiries in a window, with the qualified and won conversions, gated by
-- is_platform_admin() inside the query and executable by service_role only.
--
-- This is documentation of existing behaviour, not a behaviour change: applying
-- it to the live database replaces the function with an identical body.
--
-- Idempotent: safe to re-apply.

\set ON_ERROR_STOP on

CREATE OR REPLACE FUNCTION public.platform_admin_lead_source_breakdown(p_days INTEGER DEFAULT 30)
RETURNS TABLE(source TEXT, leads BIGINT, businesses BIGINT, qualified BIGINT, won BIGINT)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
  SELECT COALESCE(NULLIF(l.source, ''), 'unknown'),
         COUNT(*),
         COUNT(DISTINCT l.business_id),
         COUNT(*) FILTER (WHERE LOWER(COALESCE(l.status, '')) IN ('qualified', 'hot', 'converted')),
         COUNT(*) FILTER (WHERE LOWER(COALESCE(l.status, '')) IN ('won', 'converted', 'closed_won'))
    FROM public.leads l
   WHERE public.is_platform_admin()
     AND l.created_at >= now() - make_interval(days => GREATEST(COALESCE(p_days, 30), 1))
   GROUP BY 1
   ORDER BY 2 DESC;
$fn$;

DO $grants$
BEGIN
  EXECUTE 'REVOKE ALL ON FUNCTION public.platform_admin_lead_source_breakdown(INTEGER) FROM PUBLIC';
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.platform_admin_lead_source_breakdown(INTEGER) FROM anon';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.platform_admin_lead_source_breakdown(INTEGER) FROM authenticated';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.platform_admin_lead_source_breakdown(INTEGER) TO service_role';
  END IF;
END
$grants$;
