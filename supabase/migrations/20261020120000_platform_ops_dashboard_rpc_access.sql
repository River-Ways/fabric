-- Restore the application-facing platform ops RPC without weakening its authorization boundary.
-- The function itself returns only aggregate/structural data and checks is_platform_admin().
-- The broad security-surface follow-up revoked this authenticated grant, breaking the dashboard.
REVOKE ALL ON FUNCTION public.platform_ops() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.platform_ops() TO authenticated;
COMMENT ON FUNCTION public.platform_ops() IS
  'Riverwayse ops aggregator. Authenticated execution is required for the dashboard; is_platform_admin() remains the authorization boundary. Aggregate + structural only — no PII, no financials. Tenant drill-down is a separate audit-logged RPC.';
NOTIFY pgrst, 'reload schema';
