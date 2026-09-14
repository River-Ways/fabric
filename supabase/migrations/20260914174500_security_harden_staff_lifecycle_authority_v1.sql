CREATE OR REPLACE FUNCTION public.deactivate_staff(p_staff_id uuid, p_reason text DEFAULT NULL)
RETURNS public.staff LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE v_actor public.staff%ROWTYPE; v_target public.staff%ROWTYPE; v_result public.staff%ROWTYPE;
BEGIN
 SELECT * INTO v_actor FROM public.staff WHERE user_id=auth.uid() AND COALESCE(is_active,active,true) LIMIT 1;
 IF v_actor.id IS NULL OR v_actor.role NOT IN ('owner','admin','manager') THEN RAISE EXCEPTION 'Not authorized' USING errcode='42501'; END IF;
 SELECT * INTO v_target FROM public.staff WHERE id=p_staff_id AND business_id=v_actor.business_id FOR UPDATE;
 IF v_target.id IS NULL THEN RAISE EXCEPTION 'Staff member not found' USING errcode='P0002'; END IF;
 IF v_target.id=v_actor.id THEN RAISE EXCEPTION 'Cannot deactivate yourself' USING errcode='P0001'; END IF;
 IF v_target.role='owner' THEN RAISE EXCEPTION 'Only an owner may deactivate an owner' USING errcode='42501'; END IF;
 IF v_actor.role='admin' AND v_target.role='admin' THEN RAISE EXCEPTION 'Only an owner may deactivate an admin' USING errcode='42501'; END IF;
 IF v_actor.role='manager' AND v_target.role NOT IN ('staff','team_lead') THEN RAISE EXCEPTION 'Manager cannot deactivate this staff member' USING errcode='42501'; END IF;
 UPDATE public.staff SET is_active=false,deactivated_at=now(),deactivated_by=v_actor.id,deactivation_reason=nullif(trim(coalesce(p_reason,'')),''),updated_at=now() WHERE id=v_target.id RETURNING * INTO v_result;
 RETURN v_result;
END; $function$;

CREATE OR REPLACE FUNCTION public.reactivate_staff(p_staff_id uuid)
RETURNS public.staff LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE v_actor public.staff%ROWTYPE; v_target public.staff%ROWTYPE; v_result public.staff%ROWTYPE;
BEGIN
 SELECT * INTO v_actor FROM public.staff WHERE user_id=auth.uid() AND COALESCE(is_active,active,true) LIMIT 1;
 IF v_actor.id IS NULL OR v_actor.role NOT IN ('owner','admin','manager') THEN RAISE EXCEPTION 'Not authorized' USING errcode='42501'; END IF;
 SELECT * INTO v_target FROM public.staff WHERE id=p_staff_id AND business_id=v_actor.business_id FOR UPDATE;
 IF v_target.id IS NULL THEN RAISE EXCEPTION 'Staff member not found' USING errcode='P0002'; END IF;
 IF v_target.role='owner' AND v_actor.role<>'owner' THEN RAISE EXCEPTION 'Only an owner may reactivate an owner' USING errcode='42501'; END IF;
 IF v_target.role='admin' AND v_actor.role<>'owner' THEN RAISE EXCEPTION 'Only an owner may reactivate an admin' USING errcode='42501'; END IF;
 IF v_actor.role='manager' AND v_target.role NOT IN ('staff','team_lead') THEN RAISE EXCEPTION 'Manager cannot reactivate this staff member' USING errcode='42501'; END IF;
 UPDATE public.staff SET is_active=true,deactivated_at=null,deactivated_by=null,deactivation_reason=null,updated_at=now() WHERE id=v_target.id RETURNING * INTO v_result;
 RETURN v_result;
END; $function$;

REVOKE ALL ON FUNCTION public.deactivate_staff(uuid,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.deactivate_staff(uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.reactivate_staff(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.reactivate_staff(uuid) TO authenticated;
