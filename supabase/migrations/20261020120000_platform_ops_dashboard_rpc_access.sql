-- Restore the application-facing platform ops RPC without weakening its authorization boundary.
-- The function itself returns only aggregate/structural data and checks is_platform_admin().
-- The broad security-surface follow-up revoked this authenticated grant, breaking the dashboard.
REVOKE ALL ON FUNCTION public.platform_ops() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.platform_ops() TO authenticated;
COMMENT ON FUNCTION public.platform_ops() IS
  'Riverwayse ops aggregator. Authenticated execution is required for the dashboard; is_platform_admin() remains the authorization boundary. Aggregate + structural only — no PII, no financials. Tenant drill-down is a separate audit-logged RPC.';
-- The same broad revoke also disabled this authenticated admin dashboard reader.
-- It returns aggregate analytics only and retains its own is_riverways_admin() gate.
REVOKE ALL ON FUNCTION public.riverways_platform_analytics() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_platform_analytics() TO authenticated;
COMMENT ON FUNCTION public.riverways_platform_analytics() IS
  'Riverwayse platform analytics. Authenticated execution is required for the admin dashboard; is_riverways_admin() remains the authorization boundary. Aggregate metrics only.';

-- Reload after both RPC grants are applied so PostgREST sees the complete change.
NOTIFY pgrst, 'reload schema';
