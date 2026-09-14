BEGIN;

CREATE OR REPLACE FUNCTION public.create_lead_request(
  p_lead_id uuid, p_request_type text, p_title text, p_description text DEFAULT NULL,
  p_product_id uuid DEFAULT NULL, p_quantity numeric DEFAULT NULL, p_location text DEFAULT NULL,
  p_budget numeric DEFAULT NULL, p_urgency text DEFAULT 'normal', p_attachments jsonb DEFAULT '[]'::jsonb
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE v_business UUID; v_contact UUID; v_assignee UUID; v_id UUID; v_num INT; v_lead public.leads%ROWTYPE;
BEGIN
  IF p_request_type !~ '^(product|service|inspection|consultation|callback|custom)$' THEN RAISE EXCEPTION 'invalid request type: %',p_request_type; END IF;
  SELECT * INTO v_lead FROM public.leads WHERE id=p_lead_id;
  IF v_lead.id IS NULL THEN RAISE EXCEPTION 'lead not found'; END IF;
  v_business:=v_lead.business_id;
  IF NOT EXISTS(SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id=v_business) THEN RAISE EXCEPTION 'not a member' USING ERRCODE='42501'; END IF;
  IF p_product_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.products p WHERE p.id=p_product_id AND p.business_id=v_business) THEN
    RAISE EXCEPTION 'invalid product' USING ERRCODE='42501';
  END IF;
  v_assignee:=COALESCE(v_lead.assigned_to,(SELECT id FROM public.staff WHERE user_id=auth.uid() AND business_id=v_business AND COALESCE(is_active,active,true) LIMIT 1));
  v_contact:=(SELECT c.id FROM public.contacts c WHERE c.lead_id=p_lead_id AND c.business_id=v_business LIMIT 1);
  INSERT INTO public.lead_requests(business_id,lead_id,contact_id,request_type,title,description,product_id,quantity,location,budget,urgency,assigned_to,attachments)
  VALUES(v_business,p_lead_id,v_contact,p_request_type,p_title,p_description,p_product_id,p_quantity,p_location,p_budget,p_urgency,v_assignee,p_attachments)
  RETURNING id,request_number INTO v_id,v_num;
  IF EXISTS(SELECT 1 FROM public.leads WHERE id=p_lead_id AND business_id=v_business AND status='new') THEN
    UPDATE public.leads SET status='contacted',contacted_at=NOW() WHERE id=p_lead_id AND business_id=v_business;
  END IF;
  INSERT INTO public.demand_activity(business_id,lead_id,actor_staff_id,action,entity_type,entity_id,details)
  VALUES(v_business,p_lead_id,v_assignee,'request.created','request',v_id,jsonb_build_object('request_type',p_request_type,'request_number',v_num,'title',p_title));
  RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_meeting(
  p_business_id uuid, p_title text, p_scheduled_start timestamptz DEFAULT NULL,
  p_scheduled_end timestamptz DEFAULT NULL, p_meeting_type text DEFAULT 'internal',
  p_visibility text DEFAULT 'business', p_description text DEFAULT NULL,
  p_created_by uuid DEFAULT NULL, p_board_committee_id uuid DEFAULT NULL
) RETURNS TABLE(meeting_id uuid, join_token text)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE v_staff_id UUID; v_meeting_id UUID; v_token TEXT;
BEGIN
  IF NULLIF(p_business_id::TEXT,'') IS NULL OR NULLIF(p_title,'') IS NULL THEN RAISE EXCEPTION 'business_id and title are required.' USING ERRCODE='22023'; END IF;
  SELECT cs.id INTO v_staff_id FROM public.get_current_staff() cs WHERE cs.business_id=p_business_id LIMIT 1;
  IF v_staff_id IS NULL THEN RAISE EXCEPTION 'Not a member of this business.' USING ERRCODE='42501'; END IF;
  IF p_created_by IS NOT NULL AND p_created_by IS DISTINCT FROM v_staff_id THEN
    IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.id=p_created_by AND s.business_id=p_business_id AND COALESCE(s.is_active,s.active,true)) THEN
      RAISE EXCEPTION 'Meeting creator is not an active member of this business.' USING ERRCODE='42501';
    END IF;
    RAISE EXCEPTION 'Meeting creator must be the authenticated staff member.' USING ERRCODE='42501';
  END IF;
  IF p_board_committee_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.board_committees bc WHERE bc.id=p_board_committee_id AND bc.business_id=p_business_id AND bc.is_active
  ) THEN RAISE EXCEPTION 'Committee not found in this business.' USING ERRCODE='22023'; END IF;
  INSERT INTO public.meetings(business_id,staff_id,created_by,title,description,meeting_type,scheduled_start,scheduled_end,visibility,status,board_committee_id,date)
  VALUES(p_business_id,v_staff_id,v_staff_id,p_title,p_description,COALESCE(p_meeting_type,'internal'),p_scheduled_start,p_scheduled_end,COALESCE(p_visibility,'business'),'scheduled',p_board_committee_id,COALESCE(p_scheduled_start::date,CURRENT_DATE))
  RETURNING id INTO v_meeting_id;
  v_token:=encode(gen_random_bytes(24),'hex');
  INSERT INTO public.meeting_participants(meeting_id,staff_id,user_id,role,status) VALUES(v_meeting_id,v_staff_id,auth.uid(),'host','invited');
  PERFORM public.emit_business_event(p_business_id:=p_business_id,p_event_type:='meeting_created',p_entity_type:='meeting',p_entity_id:=v_meeting_id,p_payload:=jsonb_build_object('meeting_id',v_meeting_id,'title',p_title,'board_committee_id',p_board_committee_id,'governance',true),p_actor_id:=v_staff_id);
  RETURN QUERY SELECT v_meeting_id,v_token;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_lead_request(uuid,text,text,text,uuid,numeric,text,numeric,text,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_lead_request(uuid,text,text,text,uuid,numeric,text,numeric,text,jsonb) TO authenticated;
REVOKE ALL ON FUNCTION public.create_meeting(uuid,text,timestamptz,timestamptz,text,text,text,uuid,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_meeting(uuid,text,timestamptz,timestamptz,text,text,text,uuid,uuid) TO authenticated;

COMMIT;
