-- Calendar group-scope RLS and tenant-binding contract.

DO $$
DECLARE
  v_name TEXT;
  v_policy RECORD;
  v_expression TEXT;
  v_required TEXT[] := ARRAY[
    'events_select_group_scope',
    'events_update_group_scope',
    'event_participants_select_group_scope',
    'event_participants_insert_group_scope',
    'events_tenant_binding_insert',
    'events_tenant_binding_update',
    'event_participants_tenant_binding_insert'
  ];
BEGIN
  FOREACH v_name IN ARRAY v_required LOOP
    SELECT policyname, tablename, concat_ws(' ', qual, with_check) AS expression
    INTO v_policy
    FROM pg_policies
    WHERE schemaname='public' AND policyname=v_name;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'FAIL: calendar group-scope policy missing: %', v_name;
    END IF;
    v_expression := lower(v_policy.expression);
    IF position('is_business_member' IN v_expression) = 0
       AND position('get_current_accessible_businesses' IN v_expression) = 0 THEN
      RAISE EXCEPTION 'FAIL: calendar policy % lacks canonical business scope', v_name;
    END IF;
  END LOOP;

  FOREACH v_name IN ARRAY ARRAY[
    'events_select_group_scope',
    'events_update_group_scope',
    'event_participants_select_group_scope',
    'event_participants_insert_group_scope'
  ] LOOP
    SELECT concat_ws(' ', qual, with_check) INTO v_expression
    FROM pg_policies
    WHERE schemaname='public' AND policyname=v_name;
    IF position('organization_scope' IN lower(v_expression)) = 0
       OR position('group_owner' IN lower(v_expression)) = 0
       OR position('group_admin' IN lower(v_expression)) = 0 THEN
      RAISE EXCEPTION 'FAIL: calendar policy % is not restricted to organization-scope group roles', v_name;
    END IF;
  END LOOP;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='events'
      AND policyname='events_tenant_binding_insert'
      AND permissive='RESTRICTIVE'
      AND with_check ILIKE '%organizer_id%'
      AND with_check ILIKE '%business_id%'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='events'
      AND policyname='events_tenant_binding_update'
      AND permissive='RESTRICTIVE'
      AND with_check ILIKE '%organizer_id%'
      AND with_check ILIKE '%business_id%'
  ) THEN
    RAISE EXCEPTION 'FAIL: calendar event organizer is not restrictively bound to its business';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='event_participants'
      AND policyname='event_participants_tenant_binding_insert'
      AND permissive='RESTRICTIVE'
      AND with_check ILIKE '%staff_id%'
      AND with_check ILIKE '%business_id%'
  ) THEN
    RAISE EXCEPTION 'FAIL: calendar participant can be associated with a foreign-business staff row';
  END IF;

  -- Creating a calendar event still requires the existing local staff policy.
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='events'
      AND policyname='Events create'
      AND cmd='INSERT'
      AND with_check ILIKE '%get_current_staff%'
  ) THEN
    RAISE EXCEPTION 'FAIL: calendar event creation lost its local staff identity requirement';
  END IF;
END
$$;
