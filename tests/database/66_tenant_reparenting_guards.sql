-- Tenant reparenting guard inventory and immutable-scope contract.

DO $$
DECLARE
  v_count integer;
  v_required text[] := ARRAY[
    'prevent_departments_business_reparenting',
    'prevent_teams_business_reparenting',
    'prevent_meetings_business_reparenting',
    'prevent_events_business_reparenting',
    'prevent_staff_assignments_business_reparenting',
    'prevent_meeting_participants_reparenting',
    'prevent_event_participants_reparenting',
    'prevent_meeting_media_reparenting',
    'prevent_meeting_captures_business_reparenting',
    'prevent_meeting_captures_meeting_reparenting'
  ];
  v_name text;
BEGIN
  FOREACH v_name IN ARRAY v_required LOOP
    IF NOT EXISTS (
      SELECT 1
      FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public'
        AND t.tgname = v_name
        AND NOT t.tgisinternal
        AND t.tgenabled <> 'D'
    ) THEN
      RAISE EXCEPTION 'FAIL: tenant reparenting trigger missing or disabled: %', v_name;
    END IF;
  END LOOP;

  IF position('IS DISTINCT FROM' IN upper(
      pg_get_functiondef('public.prevent_tenant_scope_reparenting()'::regprocedure)
  )) = 0 THEN
    RAISE EXCEPTION 'FAIL: tenant reparenting trigger function does not compare old/new scope';
  END IF;

  IF has_function_privilege('authenticated', 'public.prevent_tenant_scope_reparenting()', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: browser role can execute internal tenant trigger function directly';
  END IF;
END
$$;
