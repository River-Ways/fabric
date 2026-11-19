-- Meeting group-scope RLS contract.
-- Run after 20261119170000_meeting_group_scope_rls.sql and the final RPC closure.

DO $$
DECLARE
  v_policy RECORD;
  v_expression TEXT;
  v_name TEXT;
  v_required TEXT[] := ARRAY[
    'meetings_select_accessible_business',
    'meetings_update_accessible_business',
    'meeting_captures_select_accessible_business',
    'meeting_media_select_accessible_business',
    'meeting_participants_select_accessible_business',
    'meeting_participants_insert_accessible_business',
    'meeting_participants_update_accessible_business',
    'meeting_participants_delete_accessible_business',
    'meeting_participant_events_select_accessible_business',
    'meeting_participant_events_insert_accessible_business',
    'meeting_chat_select_accessible_business',
    'meeting_participants_tenant_binding_insert',
    'meeting_participants_tenant_binding_update',
    'meeting_participant_events_tenant_binding_insert',
    'meetings_tenant_binding_insert',
    'meetings_tenant_binding_update'
  ];
BEGIN
  FOREACH v_name IN ARRAY v_required LOOP
    SELECT policyname, concat_ws(' ', qual, with_check) AS expression
    INTO v_policy
    FROM pg_policies
    WHERE schemaname = 'public'
      AND policyname = v_name;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'FAIL: accessible-business meeting policy missing: %', v_name;
    END IF;
    v_expression := lower(v_policy.expression);
    IF position('is_business_member' IN v_expression) = 0 THEN
      RAISE EXCEPTION 'FAIL: meeting policy % does not use canonical accessible-business authorization', v_name;
    END IF;
  END LOOP;

  IF position('public.is_business_member(p_business_id)' IN
      pg_get_functiondef('public.get_events_in_range(uuid,timestamp with time zone,timestamp with time zone)'::regprocedure)) = 0 THEN
    RAISE EXCEPTION 'FAIL: calendar event range RPC excludes organization-level accessible businesses';
  END IF;

  IF position('public.is_business_member(p_business_id)' IN
      pg_get_functiondef('public.get_org_chart(uuid)'::regprocedure)) = 0 THEN
    RAISE EXCEPTION 'FAIL: organization chart RPC excludes organization-level accessible businesses';
  END IF;

  IF position('COALESCE(s.is_active, s.active, true)' IN
      pg_get_functiondef('public.get_org_chart(uuid)'::regprocedure)) = 0 THEN
    RAISE EXCEPTION 'FAIL: organization chart RPC hides legacy nullable-active staff';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'meeting_participants'
      AND policyname = 'meeting_participants_tenant_binding_insert'
      AND permissive = 'RESTRICTIVE'
      AND with_check ILIKE '%staff_id%'
      AND with_check ILIKE '%business_id%'
  ) THEN
    RAISE EXCEPTION 'FAIL: participant insert is not restrictively bound to its meeting business';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'meeting_participants'
      AND policyname = 'meeting_participants_tenant_binding_update'
      AND permissive = 'RESTRICTIVE'
      AND with_check ILIKE '%staff_id%'
      AND with_check ILIKE '%business_id%'
  ) THEN
    RAISE EXCEPTION 'FAIL: participant update is not restrictively bound to its meeting business';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'meeting_participant_events'
      AND policyname = 'meeting_participant_events_tenant_binding_insert'
      AND permissive = 'RESTRICTIVE'
      AND with_check ILIKE '%participant_id%'
      AND with_check ILIKE '%meeting_id%'
  ) THEN
    RAISE EXCEPTION 'FAIL: participant event can be attached to another meeting participant';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'meetings'
      AND policyname = 'meetings_tenant_binding_insert'
      AND permissive = 'RESTRICTIVE'
      AND with_check ILIKE '%staff_id%'
      AND with_check ILIKE '%business_id%'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'meetings'
      AND policyname = 'meetings_tenant_binding_update'
      AND permissive = 'RESTRICTIVE'
      AND with_check ILIKE '%staff_id%'
      AND with_check ILIKE '%business_id%'
  ) THEN
    RAISE EXCEPTION 'FAIL: meeting host identity is not restrictively bound to its business';
  END IF;

  -- Creating a meeting still requires a real staff identity in that business.
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'meetings'
      AND policyname = 'meetings_insert_member'
      AND cmd = 'INSERT'
      AND with_check ILIKE '%get_current_staff%'
  ) THEN
    RAISE EXCEPTION 'FAIL: meeting creation lost its direct staff identity requirement';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'meetings'
      AND policyname = 'meetings_insert_accessible_business'
  ) THEN
    RAISE EXCEPTION 'FAIL: organization scope must not invent a staff identity for meeting creation';
  END IF;
END
$$;
