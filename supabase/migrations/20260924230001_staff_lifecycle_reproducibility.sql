-- Canonical staff lifecycle definitions captured from the live production schema.

-- This migration makes the staff membership/offboarding/reactivation contract reproducible.

BEGIN;

CREATE OR REPLACE FUNCTION public.get_current_membership()
 RETURNS TABLE(id uuid, business_id uuid, role text, is_active boolean)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
BEGIN
  RETURN QUERY
  SELECT s.id,s.business_id,s.role,COALESCE(s.is_active,s.active,true)
  FROM public.staff s
  WHERE s.user_id=auth.uid();
END;
$function$;


CREATE OR REPLACE FUNCTION public.offboard_staff(p_staff_id uuid, p_successor_staff_id uuid DEFAULT NULL::uuid, p_reason text DEFAULT NULL::text, p_effective_at timestamp with time zone DEFAULT now())
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_target public.staff%ROWTYPE;
  v_successor public.staff%ROWTYPE;
  v_case_id uuid;
  v_summary jsonb := '{}'::jsonb;
  v_count integer := 0;
  v_total_reassigned integer := 0;
  v_target_is_active boolean;
BEGIN
  SELECT * INTO v_actor FROM public.staff
  WHERE user_id=auth.uid() AND COALESCE(is_active,active,true)=true LIMIT 1;
  IF v_actor.id IS NULL OR v_actor.role NOT IN ('owner','admin','manager') THEN
    RAISE EXCEPTION 'Not authorized' USING errcode='42501';
  END IF;

  SELECT * INTO v_target FROM public.staff
  WHERE id=p_staff_id AND business_id=v_actor.business_id FOR UPDATE;
  IF v_target.id IS NULL THEN RAISE EXCEPTION 'Staff member not found' USING errcode='P0002'; END IF;
  v_target_is_active := COALESCE(v_target.is_active,v_target.active,true);
  IF NOT v_target_is_active THEN RAISE EXCEPTION 'Staff member is already offboarded' USING errcode='P0001'; END IF;
  IF v_target.id=v_actor.id THEN RAISE EXCEPTION 'Cannot offboard yourself' USING errcode='P0001'; END IF;
  IF v_target.role='owner' THEN RAISE EXCEPTION 'Only an owner can offboard an owner' USING errcode='42501'; END IF;
  IF v_actor.role='admin' AND v_target.role='admin' THEN RAISE EXCEPTION 'Only an owner can offboard an admin' USING errcode='42501'; END IF;
  IF v_actor.role='manager' AND v_target.role NOT IN ('staff','team_lead') THEN RAISE EXCEPTION 'Manager cannot offboard this staff member' USING errcode='42501'; END IF;

  IF p_successor_staff_id IS NOT NULL THEN
    SELECT * INTO v_successor FROM public.staff
    WHERE id=p_successor_staff_id AND business_id=v_actor.business_id
      AND COALESCE(is_active,active,true)=true FOR UPDATE;
    IF v_successor.id IS NULL THEN RAISE EXCEPTION 'Successor must be an active member of this organization' USING errcode='P0002'; END IF;
    IF v_successor.id=v_target.id THEN RAISE EXCEPTION 'Successor cannot be the departing staff member' USING errcode='P0001'; END IF;
  END IF;

  INSERT INTO public.staff_offboarding_cases(
    business_id,staff_id,successor_staff_id,initiated_by,reason,effective_at
  ) VALUES (
    v_actor.business_id,v_target.id,v_successor.id,v_actor.id,
    nullif(trim(coalesce(p_reason,'')),''),coalesce(p_effective_at,now())
  ) RETURNING id INTO v_case_id;

  -- Active operational ownership is transferred. Historical authorship, approvals,
  -- attendance, payroll, audit and employee records are deliberately preserved.
  IF v_successor.id IS NOT NULL THEN
    UPDATE public.deals SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'deals','owner_id',v_count,'reassigned',now());

    UPDATE public.leads SET assigned_to=v_successor.id WHERE assigned_to=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'leads','assigned_to',v_count,'reassigned',now());

    UPDATE public.lead_requests SET assigned_to=v_successor.id WHERE assigned_to=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'lead_requests','assigned_to',v_count,'reassigned',now());

    UPDATE public.tasks SET assignee_id=v_successor.id WHERE assignee_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'tasks','assignee_id',v_count,'reassigned',now());

    UPDATE public.tickets SET assignee_id=v_successor.id WHERE assignee_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'tickets','assignee_id',v_count,'reassigned',now());

    UPDATE public.projects SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'projects','owner_id',v_count,'reassigned',now());

    UPDATE public.customer_success_accounts SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'customer_success_accounts','owner_id',v_count,'reassigned',now());

    UPDATE public.customer_success_actions SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'customer_success_actions','owner_id',v_count,'reassigned',now());

    UPDATE public.business_risks SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'business_risks','owner_id',v_count,'reassigned',now());

    UPDATE public.strategic_objectives SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'strategic_objectives','owner_id',v_count,'reassigned',now());

    UPDATE public.key_results SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'key_results','owner_id',v_count,'reassigned',now());

    UPDATE public.reality_gaps SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'reality_gaps','owner_id',v_count,'reassigned',now());

    UPDATE public.chat_conversations SET assigned_to=v_successor.id WHERE assigned_to=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'chat_conversations','assigned_to',v_count,'reassigned',now());

    UPDATE public.portal_tickets SET assigned_to=v_successor.id WHERE assigned_to=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'portal_tickets','assigned_to',v_count,'reassigned',now());

    UPDATE public.quality_checks SET assigned_to=v_successor.id WHERE assigned_to=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'quality_checks','assigned_to',v_count,'reassigned',now());

    UPDATE public.field_visits SET assigned_staff_id=v_successor.id WHERE assigned_staff_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'field_visits','assigned_staff_id',v_count,'reassigned',now());

    UPDATE public.maintenance_records SET assigned_to=v_successor.id WHERE assigned_to=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'maintenance_records','assigned_to',v_count,'reassigned',now());

    UPDATE public.quotes SET assigned_to=v_successor.id WHERE assigned_to=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'quotes','assigned_to',v_count,'reassigned',now());

    UPDATE public.sales_orders SET assigned_to=v_successor.id WHERE assigned_to=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'sales_orders','assigned_to',v_count,'reassigned',now());

    UPDATE public.work_routes SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'work_routes','owner_id',v_count,'reassigned',now());

    UPDATE public.claims SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id AND COALESCE(status,'') NOT IN ('resolved','closed','completed');
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'claims','owner_id',v_count,'reassigned',now());

    UPDATE public.legal_cases SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id AND COALESCE(status,'') NOT IN ('closed','resolved','completed');
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'legal_cases','owner_id',v_count,'reassigned',now());

    UPDATE public.legal_contracts SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id AND COALESCE(status,'') NOT IN ('terminated','expired','closed','completed');
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'legal_contracts','owner_id',v_count,'reassigned',now());

    UPDATE public.legal_obligations SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id AND COALESCE(status,'') NOT IN ('completed','closed','cancelled');
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'legal_obligations','owner_id',v_count,'reassigned',now());

    UPDATE public.meeting_actions SET assignee_id=v_successor.id WHERE assignee_id=v_target.id AND business_id=v_actor.business_id AND COALESCE(status,'') NOT IN ('completed','done','cancelled','closed');
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'meeting_actions','assignee_id',v_count,'reassigned',now());

    UPDATE public.events SET organizer_id=v_successor.id WHERE organizer_id=v_target.id AND business_id=v_actor.business_id AND COALESCE(start_time, (start_date::timestamp)) >= coalesce(p_effective_at,now());
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'events','organizer_id',v_count,'reassigned',now());

    UPDATE public.resource_allocations SET staff_id=v_successor.id WHERE staff_id=v_target.id AND business_id=v_actor.business_id AND week_start >= date_trunc('week',coalesce(p_effective_at,now()))::date;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'resource_allocations','staff_id',v_count,'reassigned',now());

    -- Active entity assignments are ended for the departing user and recreated for the successor.
    INSERT INTO public.staff_assignments(business_id,staff_id,assignment_type,entity_type,entity_id,is_active,assigned_at,created_at,updated_at)
    SELECT business_id,v_successor.id,assignment_type,entity_type,entity_id,true,coalesce(p_effective_at,now()),now(),now()
    FROM public.staff_assignments
    WHERE business_id=v_actor.business_id AND staff_id=v_target.id AND is_active=true;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    UPDATE public.staff_assignments SET is_active=false,ended_at=coalesce(p_effective_at,now()),updated_at=now()
    WHERE business_id=v_actor.business_id AND staff_id=v_target.id AND is_active=true;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'staff_assignments','staff_id',v_count,'reassigned',now());

    -- Authority is policy/configuration, not historical authorship: retire the old
    -- authority rows and clone them for the successor.
    INSERT INTO public.authority_graph(
      business_id,staff_id,entity_type,scope_type,scope_id,authority_type,approval_limit,currency,policy,
      delegate_to,delegation_active,valid_from,valid_until,is_active,created_at,updated_at
    )
    SELECT business_id,v_successor.id,entity_type,scope_type,scope_id,authority_type,approval_limit,currency,policy,
      case when delegate_to=v_target.id then v_successor.id else delegate_to end,delegation_active,coalesce(p_effective_at,now()),valid_until,true,now(),now()
    FROM public.authority_graph
    WHERE business_id=v_actor.business_id AND staff_id=v_target.id AND is_active=true;
    GET DIAGNOSTICS v_count=ROW_COUNT; v_total_reassigned:=v_total_reassigned+v_count;
    UPDATE public.authority_graph SET is_active=false,valid_until=coalesce(p_effective_at,now()),updated_at=now()
    WHERE business_id=v_actor.business_id AND staff_id=v_target.id AND is_active=true;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'authority_graph','staff_id',v_count,'reassigned',now());
  END IF;

  -- Explicitly preserve employee-owned/history tables.
  INSERT INTO public.staff_offboarding_items(case_id,business_id,staff_id,successor_staff_id,table_name,column_name,records_count,action)
  SELECT v_case_id,v_actor.business_id,v_target.id,v_successor.id,'activities','staff_id',count(*)::integer,'preserved'
  FROM public.activities WHERE staff_id=v_target.id AND business_id=v_actor.business_id
  ON CONFLICT DO NOTHING;

  -- Deactivate the identity last, after all operational transfer work has succeeded.
  UPDATE public.staff
  SET is_active=false,active=false,deactivated_at=coalesce(p_effective_at,now()),
      deactivated_by=v_actor.id,deactivation_reason=nullif(trim(coalesce(p_reason,'')),''),
      updated_at=now()
  WHERE id=v_target.id;

  INSERT INTO public.staff_offboarding_items(case_id,business_id,staff_id,successor_staff_id,table_name,column_name,records_count,action)
  VALUES(v_case_id,v_actor.business_id,v_target.id,v_successor.id,'staff','identity',1,'retained');

  v_summary=jsonb_build_object(
    'case_id',v_case_id,'staff_id',v_target.id,'successor_staff_id',v_successor.id,
    'historical_records_preserved',true,'access_disabled',true,
    'active_responsibilities_reassigned',v_total_reassigned,
    'effective_at',coalesce(p_effective_at,now())
  );
  UPDATE public.staff_offboarding_cases SET summary=v_summary WHERE id=v_case_id;
  RETURN v_summary;
END;
$function$;


CREATE OR REPLACE FUNCTION public.reactivate_staff(p_staff_id uuid)
 RETURNS staff
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_actor public.staff%ROWTYPE; v_target public.staff%ROWTYPE; v_result public.staff%ROWTYPE;
BEGIN
 SELECT * INTO v_actor FROM public.staff WHERE user_id=auth.uid() AND COALESCE(is_active,active,true)=true LIMIT 1;
 IF v_actor.id IS NULL OR v_actor.role NOT IN ('owner','admin','manager') THEN RAISE EXCEPTION 'Not authorized' USING errcode='42501'; END IF;
 SELECT * INTO v_target FROM public.staff WHERE id=p_staff_id AND business_id=v_actor.business_id FOR UPDATE;
 IF v_target.id IS NULL THEN RAISE EXCEPTION 'Staff member not found' USING errcode='P0002'; END IF;
 IF COALESCE(v_target.is_active,v_target.active,true) THEN RAISE EXCEPTION 'Staff member is already active' USING errcode='P0001'; END IF;
 IF v_target.role='owner' AND v_actor.role<>'owner' THEN RAISE EXCEPTION 'Only an owner may reactivate an owner' USING errcode='42501'; END IF;
 IF v_target.role='admin' AND v_actor.role<>'owner' THEN RAISE EXCEPTION 'Only an owner may reactivate an admin' USING errcode='42501'; END IF;
 IF v_actor.role='manager' AND v_target.role NOT IN ('staff','team_lead') THEN RAISE EXCEPTION 'Manager cannot reactivate this staff member' USING errcode='42501'; END IF;
 UPDATE public.staff SET is_active=true,active=true,deactivated_at=null,deactivated_by=null,deactivation_reason=null,updated_at=now()
 WHERE id=v_target.id RETURNING * INTO v_result;
 RETURN v_result;
END;
$function$;


REVOKE EXECUTE ON FUNCTION public.get_current_membership() FROM anon;

GRANT EXECUTE ON FUNCTION public.get_current_membership() TO authenticated;

REVOKE EXECUTE ON FUNCTION public.offboard_staff(uuid,uuid,text,timestamptz) FROM anon;

GRANT EXECUTE ON FUNCTION public.offboard_staff(uuid,uuid,text,timestamptz) TO authenticated;

REVOKE EXECUTE ON FUNCTION public.reactivate_staff(uuid) FROM anon;

GRANT EXECUTE ON FUNCTION public.reactivate_staff(uuid) TO authenticated;

COMMIT;