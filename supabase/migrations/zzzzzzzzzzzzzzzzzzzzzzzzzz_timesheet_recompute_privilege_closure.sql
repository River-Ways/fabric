-- Final privilege closure after legacy blanket GRANT migrations.
-- 998-era grants can re-expose SECURITY DEFINER RPCs even after a timestamped
-- migration revokes them. Keep arbitrary timesheet-total recomputation internal.
REVOKE ALL ON FUNCTION public.recompute_timesheet_totals(UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.recompute_timesheet_totals(UUID)
  TO service_role;

-- Trigger functions are only invoked by their table triggers; authenticated
-- clients must not call the trigger helper directly.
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
