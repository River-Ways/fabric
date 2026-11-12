-- Restore tenant and caller authority for older helper RPCs that were
-- overwritten by a later compatibility migration with weaker bodies.

CREATE OR REPLACE FUNCTION public.update_leave_balance(
  p_staff_id uuid,p_leave_type_id uuid,p_days numeric,p_type text DEFAULT 'approve'
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE
  v_target public.staff%ROWTYPE;
  v_actor public.staff%ROWTYPE;
  v_balance public.leave_balances%ROWTYPE;
BEGIN
  SELECT * INTO v_target FROM public.staff
  WHERE id=p_staff_id FOR UPDATE;
  IF v_target.id IS NULL THEN RAISE EXCEPTION 'not authorized' USING ERRCODE='42501'; END IF;

  SELECT * INTO v_actor FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=v_target.business_id
    AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
  IF v_actor.id IS NULL OR v_actor.role IS NULL OR v_actor.role NOT IN ('owner','admin','manager') THEN
    RAISE EXCEPTION 'not authorized' USING ERRCODE='42501';
  END IF;
  IF p_days IS NULL OR p_days<=0 OR p_days>366 THEN
    RAISE EXCEPTION 'invalid leave days' USING ERRCODE='22023';
  END IF;
  IF p_type IS NULL OR p_type NOT IN ('approve','reject','pending') THEN
    RAISE EXCEPTION 'invalid balance operation' USING ERRCODE='22023';
  END IF;

  SELECT * INTO v_balance FROM public.leave_balances
  WHERE staff_id=v_target.id AND leave_type_id=p_leave_type_id
    AND year=EXTRACT(YEAR FROM NOW())::INT FOR UPDATE;
  IF v_balance.id IS NULL THEN RAISE EXCEPTION 'not authorized' USING ERRCODE='42501'; END IF;

  IF p_type='approve' THEN
    IF v_balance.used_days+p_days>v_balance.total_days THEN RAISE EXCEPTION 'leave balance exceeded'; END IF;
    UPDATE public.leave_balances SET used_days=used_days+p_days,
      pending_days=GREATEST(pending_days-p_days,0),updated_at=NOW() WHERE id=v_balance.id;
  ELSIF p_type='reject' THEN
    UPDATE public.leave_balances SET pending_days=GREATEST(pending_days-p_days,0),
      updated_at=NOW() WHERE id=v_balance.id;
  ELSE
    IF v_balance.pending_days+p_days>v_balance.total_days-v_balance.used_days THEN
      RAISE EXCEPTION 'leave balance exceeded';
    END IF;
    UPDATE public.leave_balances SET pending_days=pending_days+p_days,
      updated_at=NOW() WHERE id=v_balance.id;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.increment_saved_search_use(p_search_id uuid)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE v_business uuid; v_user uuid; v_shared boolean; v_actor public.staff%ROWTYPE;
BEGIN
  SELECT business_id,user_id,is_shared INTO v_business,v_user,v_shared
  FROM public.saved_searches WHERE id=p_search_id FOR UPDATE;
  IF v_business IS NULL THEN RAISE EXCEPTION 'not authorized' USING ERRCODE='42501'; END IF;

  SELECT * INTO v_actor FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=v_business
    AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'not authorized' USING ERRCODE='42501'; END IF;
  IF v_user IS DISTINCT FROM auth.uid() AND COALESCE(v_shared,false) IS NOT TRUE THEN
    RAISE EXCEPTION 'not authorized' USING ERRCODE='42501';
  END IF;
  UPDATE public.saved_searches SET use_count=use_count+1,updated_at=NOW()
  WHERE id=p_search_id AND business_id=v_business;
END;
$$;

CREATE OR REPLACE FUNCTION public.link_meeting_to_crm(
  p_meeting_id uuid,p_entity_type text,p_entity_id uuid
) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE v_business uuid; v_actor public.staff%ROWTYPE;
BEGIN
  SELECT business_id INTO v_business FROM public.meetings
  WHERE id=p_meeting_id FOR UPDATE;
  IF v_business IS NULL THEN RETURN FALSE; END IF;

  SELECT * INTO v_actor FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=v_business
    AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
  IF v_actor.id IS NULL THEN RETURN FALSE; END IF;
  IF p_entity_type IS NULL OR p_entity_type NOT IN ('lead','deal','contact','customer') THEN RETURN FALSE; END IF;
  IF p_entity_id IS NULL THEN RETURN FALSE; END IF;
  IF p_entity_type='lead' AND NOT EXISTS(SELECT 1 FROM public.leads WHERE id=p_entity_id AND business_id=v_business) THEN RETURN FALSE; END IF;
  IF p_entity_type='deal' AND NOT EXISTS(SELECT 1 FROM public.deals WHERE id=p_entity_id AND business_id=v_business) THEN RETURN FALSE; END IF;
  IF p_entity_type='contact' AND NOT EXISTS(SELECT 1 FROM public.contacts WHERE id=p_entity_id AND business_id=v_business) THEN RETURN FALSE; END IF;
  IF p_entity_type='customer' AND NOT EXISTS(SELECT 1 FROM public.customers WHERE id=p_entity_id AND business_id=v_business) THEN RETURN FALSE; END IF;
  UPDATE public.meetings SET related_entity_type=p_entity_type,related_entity_id=p_entity_id
  WHERE id=p_meeting_id AND business_id=v_business;
  RETURN FOUND;
END;
$$;

CREATE OR REPLACE FUNCTION public.increment_user_learning(p_user_id uuid,p_field text)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
BEGIN
  IF auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'not authorized' USING ERRCODE='42501';
  END IF;
  IF p_field IS NULL OR p_field !~ '^[A-Za-z0-9_-]{1,64}$' THEN
    RAISE EXCEPTION 'invalid learning field' USING ERRCODE='22023';
  END IF;
  IF p_field='suggestions_accepted' THEN
    UPDATE public.user_learning SET avg_actions_per_session=COALESCE(avg_actions_per_session,0)+1,
      updated_at=NOW() WHERE user_id=auth.uid();
  ELSE
    UPDATE public.user_learning SET top_features=jsonb_set(
      COALESCE(top_features,'[]'::jsonb),ARRAY[p_field],
      to_jsonb(COALESCE((top_features->>p_field)::INT,0)+1),true
    ),updated_at=NOW() WHERE user_id=auth.uid();
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.update_leave_balance(uuid,uuid,numeric,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.increment_saved_search_use(uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.link_meeting_to_crm(uuid,text,uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.increment_user_learning(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.update_leave_balance(uuid,uuid,numeric,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.increment_saved_search_use(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.link_meeting_to_crm(uuid,text,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.increment_user_learning(uuid,text) TO authenticated;
