BEGIN;

CREATE OR REPLACE FUNCTION public.acknowledge_incident(p_incident_id uuid, p_reason text DEFAULT NULL::text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE v_staff public.staff%ROWTYPE; v_incident public.incidents%ROWTYPE;
BEGIN
  SELECT * INTO v_staff FROM public.staff WHERE user_id=auth.uid() AND COALESCE(is_active,active,true) LIMIT 1;
  SELECT * INTO v_incident FROM public.incidents WHERE id=p_incident_id FOR UPDATE;
  IF v_staff.id IS NULL OR v_incident.id IS NULL OR v_incident.business_id IS DISTINCT FROM v_staff.business_id
     OR v_staff.role NOT IN ('owner','admin','manager') THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;
  UPDATE public.incidents SET status='investigating', acknowledged_at=NOW(), acknowledged_by=v_staff.id, acknowledged_reason=p_reason WHERE id=v_incident.id;
  INSERT INTO public.incident_timeline (incident_id,actor_id,entry_type,content,incident_status)
  VALUES (v_incident.id,v_staff.id,'acknowledgment','Incident acknowledged','investigating');
END;
$function$;

CREATE OR REPLACE FUNCTION public.acknowledge_recommendation(p_claim_id uuid, p_by uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE v_staff public.staff%ROWTYPE; v_claim public.claims%ROWTYPE;
BEGIN
  SELECT * INTO v_staff FROM public.staff WHERE user_id=auth.uid() AND COALESCE(is_active,active,true) LIMIT 1;
  SELECT * INTO v_claim FROM public.claims WHERE id=p_claim_id FOR UPDATE;
  IF v_staff.id IS NULL OR p_by IS DISTINCT FROM v_staff.id OR v_claim.id IS NULL
     OR v_claim.business_id IS DISTINCT FROM v_staff.business_id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;
  UPDATE public.claims SET status='acknowledged', acknowledged_at=NOW(), acknowledged_by=v_staff.id
  WHERE id=v_claim.id AND claim_type='RECOMMENDATION' AND status='issued';
END;
$function$;

CREATE OR REPLACE FUNCTION public.assess_four_reality_discrepancy(p_assessment_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE a RECORD; v_staff RECORD; v_intended JSONB; v_system JSONB; v_behavioural JSONB; v_outcome JSONB; v_max_diff NUMERIC; v_discrep BOOLEAN := FALSE; v_summary TEXT;
BEGIN
  SELECT * INTO v_staff FROM public.get_current_staff() LIMIT 1;
  SELECT * INTO a FROM public.four_reality_assessments WHERE id=p_assessment_id;
  IF v_staff.business_id IS NULL OR a.id IS NULL OR a.business_id IS DISTINCT FROM v_staff.business_id THEN
    RETURN jsonb_build_object('error','not authorized');
  END IF;
  v_intended:=a.indicators->'intended'; v_system:=a.indicators->'system'; v_behavioural:=a.indicators->'behavioural'; v_outcome:=a.indicators->'outcome';
  SELECT COALESCE(max(abs((i.value::NUMERIC)-(o.value::NUMERIC))),0) INTO v_max_diff
  FROM jsonb_each_text(COALESCE(v_intended,'{}'::JSONB)) i JOIN jsonb_each_text(COALESCE(v_outcome,'{}'::JSONB)) o ON i.key=o.key
  WHERE i.value ~ '^[0-9.]+$' AND o.value ~ '^[0-9.]+$';
  v_discrep:=v_max_diff>0.1 OR (v_behavioural IS NOT NULL AND v_behavioural<>v_system);
  v_summary:=CASE WHEN v_discrep THEN CONCAT('Reality gap detected: intended vs outcome divergence of ',round(v_max_diff::numeric,2),'. Avenize must surface this instead of declaring success.') ELSE 'Realities align within tolerance.' END;
  UPDATE public.four_reality_assessments SET discrepancy_detected=v_discrep,discrepancy_summary=v_summary WHERE id=a.id;
  RETURN jsonb_build_object('discrepancy_detected',v_discrep,'summary',v_summary,'max_divergence',v_max_diff);
END;
$function$;

CREATE OR REPLACE FUNCTION public.log_sso_event(p_action text, p_connection_id uuid DEFAULT NULL::uuid, p_provider_name text DEFAULT NULL::text, p_details jsonb DEFAULT '{}'::jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE v_user_id UUID:=auth.uid(); v_business_id UUID; v_connection_business UUID;
BEGIN
  SELECT business_id INTO v_business_id FROM public.staff WHERE user_id=v_user_id AND COALESCE(is_active,active,true) LIMIT 1;
  IF v_user_id IS NULL OR v_business_id IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
  IF p_connection_id IS NOT NULL THEN
    SELECT business_id INTO v_connection_business FROM public.sso_connections WHERE id=p_connection_id;
    IF v_connection_business IS DISTINCT FROM v_business_id THEN RAISE EXCEPTION 'SSO connection access denied' USING ERRCODE='42501'; END IF;
  END IF;
  INSERT INTO public.sso_audit_log (business_id,connection_id,user_id,action,provider_name,details)
  VALUES(v_business_id,p_connection_id,v_user_id,p_action,p_provider_name,COALESCE(p_details,'{}'::jsonb));
END;
$function$;

CREATE OR REPLACE FUNCTION public.log_ticket_activity(p_ticket_id uuid, p_action text, p_details jsonb DEFAULT NULL::jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE v_staff public.staff%ROWTYPE; v_business_id UUID;
BEGIN
  SELECT * INTO v_staff FROM public.staff WHERE user_id=auth.uid() AND COALESCE(is_active,active,true) LIMIT 1;
  SELECT business_id INTO v_business_id FROM public.tickets WHERE id=p_ticket_id;
  IF v_staff.id IS NULL OR v_business_id IS NULL OR v_business_id IS DISTINCT FROM v_staff.business_id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;
  INSERT INTO public.ticket_activity(ticket_id,staff_id,action,details) VALUES(p_ticket_id,v_staff.id,p_action,p_details);
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.acknowledge_incident(uuid,text) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.acknowledge_recommendation(uuid,uuid) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.assess_four_reality_discrepancy(uuid) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.log_sso_event(text,uuid,text,jsonb) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.log_ticket_activity(uuid,text,jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.acknowledge_incident(uuid,text) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.acknowledge_recommendation(uuid,uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.assess_four_reality_discrepancy(uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.log_sso_event(text,uuid,text,jsonb) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.log_ticket_activity(uuid,text,jsonb) TO authenticated, service_role;

COMMIT;
