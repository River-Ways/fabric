CREATE OR REPLACE FUNCTION public.create_action_task(p_action_id uuid, p_title text, p_assignee_id uuid DEFAULT NULL::uuid, p_due_date date DEFAULT NULL::date, p_priority text DEFAULT 'medium'::text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions','auth','storage','pg_temp' AS $$
DECLARE v_staff RECORD; v_action RECORD; v_task_id uuid;
BEGIN
 SELECT * INTO v_staff FROM public.get_current_staff() LIMIT 1;
 IF v_staff.business_id IS NULL THEN RETURN NULL; END IF;
 SELECT * INTO v_action FROM public.meeting_actions WHERE id=p_action_id AND business_id=v_staff.business_id;
 IF v_action.id IS NULL THEN RETURN NULL; END IF;
 IF p_assignee_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.staff s WHERE s.id=p_assignee_id AND s.business_id=v_staff.business_id AND COALESCE(s.is_active,s.active,true)) THEN RETURN NULL; END IF;
 INSERT INTO public.tasks(business_id,title,assignee_id,due_date,priority,status,created_by) VALUES(v_action.business_id,p_title,p_assignee_id,p_due_date,p_priority,'todo',v_staff.id) RETURNING id INTO v_task_id;
 UPDATE public.meeting_actions SET task_id=v_task_id,status='in_progress' WHERE id=p_action_id AND business_id=v_staff.business_id;
 BEGIN PERFORM public.emit_business_event(v_staff.business_id,'meeting_action_to_task',v_task_id,jsonb_build_object('action_id',p_action_id,'meeting_id',v_action.meeting_id)); EXCEPTION WHEN OTHERS THEN NULL; END;
 RETURN v_task_id;
END $$;

CREATE OR REPLACE FUNCTION public.create_requisition(p_title text, p_category_id uuid DEFAULT NULL::uuid, p_description text DEFAULT NULL::text, p_amount numeric DEFAULT NULL::numeric, p_items jsonb DEFAULT '[]'::jsonb, p_priority text DEFAULT 'normal'::text, p_needed_by date DEFAULT NULL::date, p_reason text DEFAULT NULL::text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions','auth','storage','pg_temp' AS $$
DECLARE v_req_id uuid; v_staff public.staff%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_staff FROM public.staff WHERE user_id=auth.uid() AND COALESCE(is_active,active,true) LIMIT 1;
 IF v_staff.id IS NULL THEN RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501'; END IF;
 IF p_category_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.requisition_categories c WHERE c.id=p_category_id AND c.business_id=v_staff.business_id) THEN RAISE EXCEPTION 'Invalid category for business' USING ERRCODE='42501'; END IF;
 IF COALESCE(p_amount,0)<0 THEN RAISE EXCEPTION 'Amount cannot be negative' USING ERRCODE='23514'; END IF;
 INSERT INTO public.requisitions(id,business_id,category_id,requester_id,title,description,amount,items,priority,needed_by,reason,status) VALUES(gen_random_uuid(),v_staff.business_id,p_category_id,v_staff.id,p_title,p_description,p_amount,p_items,p_priority,p_needed_by,p_reason,'draft') RETURNING id INTO v_req_id;
 RETURN v_req_id;
END $$;

CREATE OR REPLACE FUNCTION public.create_field_visit(p_assigned_staff_id uuid, p_customer_name text, p_customer_phone text DEFAULT NULL::text, p_customer_address text DEFAULT NULL::text, p_lat numeric DEFAULT NULL::numeric, p_lng numeric DEFAULT NULL::numeric, p_radius_meters numeric DEFAULT 150, p_scheduled_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_notes text DEFAULT NULL::text)
RETURNS public.field_visits LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions','auth','storage','pg_temp' AS $$
DECLARE v_staff public.staff%rowtype; v_assignee public.staff%rowtype; v_visit public.field_visits%rowtype;
BEGIN
 SELECT * INTO v_staff FROM public.staff WHERE user_id=auth.uid() AND COALESCE(is_active,active,true) LIMIT 1;
 IF v_staff.id IS NULL OR v_staff.role NOT IN ('owner','admin','manager','team_lead') THEN RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_assignee FROM public.staff WHERE id=p_assigned_staff_id AND business_id=v_staff.business_id AND COALESCE(is_active,active,true) LIMIT 1;
 IF v_assignee.id IS NULL THEN RAISE EXCEPTION 'INVALID_ASSIGNEE' USING ERRCODE='P0001'; END IF;
 IF p_radius_meters IS NULL OR p_radius_meters<0 OR p_radius_meters>50000 THEN RAISE EXCEPTION 'INVALID_RADIUS' USING ERRCODE='22023'; END IF;
 INSERT INTO public.field_visits(business_id,assigned_staff_id,customer_name,customer_phone,customer_address,latitude,longitude,radius_meters,scheduled_at,notes,created_by) VALUES(v_staff.business_id,p_assigned_staff_id,p_customer_name,p_customer_phone,p_customer_address,p_lat,p_lng,p_radius_meters,p_scheduled_at,p_notes,v_staff.id) RETURNING * INTO v_visit;
 RETURN v_visit;
END $$;

REVOKE ALL ON FUNCTION public.create_action_task(uuid,text,uuid,date,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_action_task(uuid,text,uuid,date,text) TO authenticated;
REVOKE ALL ON FUNCTION public.create_requisition(text,uuid,text,numeric,jsonb,text,date,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_requisition(text,uuid,text,numeric,jsonb,text,date,text) TO authenticated;
REVOKE ALL ON FUNCTION public.create_field_visit(uuid,text,text,text,numeric,numeric,numeric,timestamptz,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_field_visit(uuid,text,text,text,numeric,numeric,numeric,timestamptz,text) TO authenticated;