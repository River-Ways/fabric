-- Security red-team closure: cross-business aggregate RPC must not be directly callable by tenants.
REVOKE EXECUTE ON FUNCTION public.sector_module_usage() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sector_module_usage() TO service_role;
