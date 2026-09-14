-- Production hardening already applied to live database.
-- This migration records the exact live security boundary in source control.
-- SECURITY DEFINER cost governor functions must never be executable by anon.

REVOKE EXECUTE ON FUNCTION public.cost_governor() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.cost_governor(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.cost_governor() TO authenticated;
GRANT EXECUTE ON FUNCTION public.cost_governor(uuid) TO authenticated;
