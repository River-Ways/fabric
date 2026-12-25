-- Final privilege closure after every legacy blanket-GRANT migration.
-- The timestamped migration runs before the repository's long z-prefixed
-- reconciliation files, including the 998 blanket function grant. Revoke
-- again here so the intended service-role-only boundary is the final state.
REVOKE ALL ON FUNCTION public.recompute_timesheet_totals(UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.recompute_timesheet_totals(UUID)
  TO service_role;

REVOKE ALL ON FUNCTION public.timesheet_recompute_on_entry_change()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.timesheet_recompute_on_entry_change()
  TO service_role;

DO $verify$
BEGIN
  IF has_function_privilege('authenticated', 'public.recompute_timesheet_totals(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated can execute arbitrary timesheet total recomputation';
  END IF;
  IF has_function_privilege('anon', 'public.recompute_timesheet_totals(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anonymous can execute arbitrary timesheet total recomputation';
  END IF;
  IF NOT has_function_privilege('service_role', 'public.recompute_timesheet_totals(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role lost timesheet total recomputation access';
  END IF;
  IF has_function_privilege('authenticated', 'public.timesheet_recompute_on_entry_change()', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated can execute timesheet trigger helper';
  END IF;
END
$verify$;
