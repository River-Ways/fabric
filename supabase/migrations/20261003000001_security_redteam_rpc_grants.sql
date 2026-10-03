-- Security red-team closure: cross-business aggregate RPC must not be directly callable by tenants.
-- sector_module_usage() is intentionally consumed by the privileged builder_dashboard()
-- SECURITY DEFINER aggregator. Direct authenticated execution exposed cross-business
-- adoption/usage aggregates to any signed-in caller.
REVOKE EXECUTE ON FUNCTION public.sector_module_usage() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sector_module_usage() TO service_role;
