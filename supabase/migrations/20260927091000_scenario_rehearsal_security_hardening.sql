-- Harden the scenario rehearsal endpoint: execute with caller RLS.
ALTER FUNCTION public.run_scenario_rehearsal(UUID, TEXT, JSONB) SECURITY INVOKER;
REVOKE ALL ON FUNCTION public.run_scenario_rehearsal(UUID, TEXT, JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.run_scenario_rehearsal(UUID, TEXT, JSONB) TO authenticated;
