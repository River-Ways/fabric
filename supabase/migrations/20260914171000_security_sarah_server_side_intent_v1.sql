BEGIN;

CREATE OR REPLACE FUNCTION public.create_sarah_action_run(
  p_business_id UUID,
  p_question TEXT,
  p_node_id TEXT,
  p_action_type TEXT,
  p_action_payload JSONB,
  p_risk TEXT,
  p_approval_required BOOLEAN
) RETURNS UUID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public
AS $function$
DECLARE
  v_staff_id UUID;
  v_run_id UUID;
  v_status TEXT;
  v_expires TIMESTAMPTZ;
  v_effective_risk TEXT;
  v_effective_approval BOOLEAN;
  v_target_id UUID;
BEGIN
  SELECT id INTO v_staff_id FROM staff
  WHERE business_id=p_business_id AND user_id=auth.uid() AND is_active=TRUE LIMIT 1;
  IF v_staff_id IS NULL THEN RAISE EXCEPTION 'Active business membership required' USING ERRCODE='42501'; END IF;
  IF p_question IS NULL OR length(trim(p_question))=0 OR length(p_question)>2000 THEN RAISE EXCEPTION 'Invalid Sarah action question' USING ERRCODE='22023'; END IF;
  IF p_node_id IS NULL OR length(trim(p_node_id))=0 OR length(p_node_id)>200 THEN RAISE EXCEPTION 'Invalid Sarah action node' USING ERRCODE='22023'; END IF;
  IF p_action_type NOT IN ('create_task','send_notification','update_deal') THEN RAISE EXCEPTION 'Unsupported Sarah action type' USING ERRCODE='22023'; END IF;

  IF p_action_type='update_deal' THEN
    v_effective_risk:='medium';
    v_effective_approval:=TRUE;
    IF (p_action_payload->>'deal_id') IS NULL THEN RAISE EXCEPTION 'update_deal requires deal_id' USING ERRCODE='22023'; END IF;
    v_target_id:=(p_action_payload->>'deal_id')::UUID;
    IF NOT EXISTS (SELECT 1 FROM deals WHERE id=v_target_id AND business_id=p_business_id) THEN RAISE EXCEPTION 'Deal is not in the active business' USING ERRCODE='42501'; END IF;
  ELSIF p_action_type='create_task' THEN
    v_effective_risk:=CASE WHEN trim(p_question) ~* '\m(delete|remove|cancel|refund|pay|transfer|approve|reject|change permission|disable|send externally|close deal|move deal|update deal)\M' THEN 'medium' ELSE 'low' END;
    v_effective_approval:=v_effective_risk<>'low' OR COALESCE(p_approval_required,FALSE);
    IF (p_action_payload->>'assigned_to') IS NOT NULL AND NOT EXISTS (
      SELECT 1 FROM staff s WHERE s.id=(p_action_payload->>'assigned_to')::UUID AND s.business_id=p_business_id AND s.is_active=TRUE
    ) THEN RAISE EXCEPTION 'Task assignee is not in the active business' USING ERRCODE='42501'; END IF;
  ELSE
    v_effective_risk:=CASE WHEN trim(p_question) ~* '\m(delete|remove|cancel|refund|pay|transfer|approve|reject|change permission|disable|send externally|close deal|move deal|update deal)\M' THEN 'medium' ELSE 'low' END;
    v_effective_approval:=v_effective_risk<>'low' OR COALESCE(p_approval_required,FALSE);
    IF (p_action_payload->>'user_id') IS NULL THEN RAISE EXCEPTION 'send_notification requires user_id' USING ERRCODE='22023'; END IF;
    IF NOT EXISTS (
      SELECT 1 FROM staff s WHERE s.user_id=(p_action_payload->>'user_id')::UUID AND s.business_id=p_business_id AND s.is_active=TRUE
    ) THEN RAISE EXCEPTION 'Notification recipient is not in the active business' USING ERRCODE='42501'; END IF;
  END IF;

  v_status:=CASE WHEN v_effective_approval THEN 'awaiting_approval' ELSE 'requested' END;
  v_expires:=CASE WHEN v_effective_approval THEN NOW()+INTERVAL '30 minutes' ELSE NULL END;

  INSERT INTO sarah_action_runs(
    business_id,requester_id,question,node_id,action_type,action_payload,
    risk,status,approval_required,expires_at
  ) VALUES(
    p_business_id,v_staff_id,trim(p_question),p_node_id,p_action_type,
    COALESCE(p_action_payload,'{}'::JSONB),v_effective_risk,v_status,
    v_effective_approval,v_expires
  ) RETURNING id INTO v_run_id;

  IF v_effective_approval THEN
    INSERT INTO sarah_action_approvals(run_id,business_id,requester_id,expires_at)
    VALUES(v_run_id,p_business_id,v_staff_id,v_expires);
  END IF;
  RETURN v_run_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_sarah_action_run(UUID,TEXT,TEXT,TEXT,JSONB,TEXT,BOOLEAN) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_sarah_action_run(UUID,TEXT,TEXT,TEXT,JSONB,TEXT,BOOLEAN) TO authenticated;

COMMIT;
