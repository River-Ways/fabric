-- =============================================================================
-- Pin the SECURITY DEFINER business-event emitter to its trusted schema path.
-- =============================================================================
-- The role-authorization closure replaces emit_business_event() with a
-- SECURITY DEFINER body that resolves business_events and
-- process_business_event by unqualified names. Without a function-level
-- search_path, those references inherit the invoking session's path. Staff
-- INSERT triggers call this function before the RLS attack fixture switches
-- roles, and the event lookup can fail with "relation business_events does
-- not exist" when the caller's path excludes public.
--
-- Keep the existing function body and grants unchanged; pin only its
-- resolution context. This is forward-only and safe to apply repeatedly.
ALTER FUNCTION public.emit_business_event(
  uuid,
  text,
  text,
  uuid,
  jsonb,
  jsonb,
  text,
  uuid,
  text,
  numeric
) SET search_path = public, pg_temp;
