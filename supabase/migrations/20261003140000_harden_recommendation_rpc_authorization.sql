-- Harden recommendation mutation RPCs against cross-business and caller-spoofing.
CREATE OR REPLACE FUNCTION public.acknowledge_recommendation(p_claim_id uuid,p_by uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $function$
DECLARE v_business_id uuid;
BEGIN
  SELECT business_id INTO v_business_id FROM public.claims
  WHERE id=p_claim_id AND claim_type='RECOMMENDATION' AND status='issued';
  IF v_business_id IS NULL THEN RAISE EXCEPTION 'Recommendation claim not found'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id=p_by AND s.business_id=v_business_id AND s.user_id=auth.uid()
      AND coalesce(s.active,true)=true
  ) THEN RAISE EXCEPTION 'not authorized for business'; END IF;
  UPDATE public.claims
  SET status='acknowledged',acknowledged_at=now(),acknowledged_by=p_by
  WHERE id=p_claim_id AND claim_type='RECOMMENDATION' AND status='issued';
END;
$function$;

CREATE OR REPLACE FUNCTION public.set_recommendation_decision(p_claim_id uuid,p_accepted boolean,p_by uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $function$
DECLARE v_business_id uuid;
BEGIN
  SELECT business_id INTO v_business_id FROM public.claims
  WHERE id=p_claim_id AND claim_type='RECOMMENDATION' AND status IN ('issued','acknowledged');
  IF v_business_id IS NULL THEN RAISE EXCEPTION 'Recommendation claim not found'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id=p_by AND s.business_id=v_business_id AND s.user_id=auth.uid()
      AND coalesce(s.active,true)=true
  ) THEN RAISE EXCEPTION 'not authorized for business'; END IF;
  UPDATE public.claims
  SET status=CASE WHEN p_accepted THEN 'accepted' ELSE 'rejected' END,
      decision_at=now(),decision_by=p_by,accepted=p_accepted
  WHERE id=p_claim_id AND claim_type='RECOMMENDATION' AND status IN ('issued','acknowledged');
END;
$function$;

CREATE OR REPLACE FUNCTION public.mark_recommendation_acted(p_claim_id uuid,p_action_type text,p_action_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $function$
DECLARE v_business_id uuid;
BEGIN
  SELECT business_id INTO v_business_id FROM public.claims
  WHERE id=p_claim_id AND claim_type='RECOMMENDATION';
  IF v_business_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.staff s WHERE s.business_id=v_business_id AND s.user_id=auth.uid()
      AND coalesce(s.active,true)=true
  ) THEN RAISE EXCEPTION 'not authorized for business'; END IF;
  UPDATE public.claims
  SET action_type=p_action_type,action_id=p_action_id,acted_at=now(),status='acted'
  WHERE id=p_claim_id AND claim_type='RECOMMENDATION';
END;
$function$;

CREATE OR REPLACE FUNCTION public.record_recommendation_outcome(p_claim_id uuid,p_actual_impact jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $function$
DECLARE v_business_id uuid;
BEGIN
  SELECT business_id INTO v_business_id FROM public.claims
  WHERE id=p_claim_id AND claim_type='RECOMMENDATION';
  IF v_business_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.staff s WHERE s.business_id=v_business_id AND s.user_id=auth.uid()
      AND coalesce(s.active,true)=true
  ) THEN RAISE EXCEPTION 'not authorized for business'; END IF;
  UPDATE public.claims
  SET actual_impact=p_actual_impact,outcome_recorded_at=now(),status='outcome_recorded'
  WHERE id=p_claim_id AND claim_type='RECOMMENDATION';
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.acknowledge_recommendation(uuid,uuid) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.acknowledge_recommendation(uuid,uuid) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.set_recommendation_decision(uuid,boolean,uuid) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.set_recommendation_decision(uuid,boolean,uuid) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.mark_recommendation_acted(uuid,text,uuid) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.mark_recommendation_acted(uuid,text,uuid) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.record_recommendation_outcome(uuid,jsonb) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.record_recommendation_outcome(uuid,jsonb) TO authenticated;
