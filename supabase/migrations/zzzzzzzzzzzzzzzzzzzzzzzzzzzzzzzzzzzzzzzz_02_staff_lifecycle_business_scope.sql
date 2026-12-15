-- Resolve deactivate/reactivate authority inside the target business.
--
-- The original staff lifecycle RPCs selected an arbitrary active staff row for
-- auth.uid() with LIMIT 1, then scoped the target to that row's business. A
-- multi-business operator with different roles could therefore be denied a
-- valid operation or have the wrong role considered. Resolve the target tenant
-- first, then require exactly one active actor membership in that tenant.
--
-- Preserve the existing role matrix and state transitions. The dual active
-- flags remain synchronized by sync_staff_active_flag(); predicates below also
-- fail closed if the flags ever drift.

BEGIN;

CREATE OR REPLACE FUNCTION public.deactivate_staff(
  p_staff_id uuid,
  p_reason text DEFAULT NULL
) RETURNS public.staff
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_target public.staff%ROWTYPE;
  v_target_business_id uuid;
  v_actor_count integer;
  v_result public.staff%ROWTYPE;
BEGIN
  SELECT t.business_id INTO v_target_business_id
  FROM public.staff t
  WHERE t.id = p_staff_id;

  IF v_target_business_id IS NULL THEN
    RAISE EXCEPTION 'Staff member not found' USING errcode='P0002';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count = 0 THEN
    -- Do not disclose that the target exists in another tenant.
    RAISE EXCEPTION 'Staff member not found' USING errcode='P0002';
  END IF;
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Ambiguous actor membership in target business' USING errcode='42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_actor.id IS NULL OR v_actor.role NOT IN ('owner','admin','manager') THEN
    RAISE EXCEPTION 'Not authorized' USING errcode='42501';
  END IF;

  SELECT * INTO v_target
  FROM public.staff t
  WHERE t.id = p_staff_id
    AND t.business_id = v_target_business_id
  FOR UPDATE;

  IF v_target.id IS NULL THEN
    RAISE EXCEPTION 'Staff member not found' USING errcode='P0002';
  END IF;
  IF v_target.id = v_actor.id THEN
    RAISE EXCEPTION 'Cannot deactivate yourself' USING errcode='P0001';
  END IF;
  IF v_target.role = 'owner' THEN
    RAISE EXCEPTION 'Only an owner may deactivate an owner' USING errcode='42501';
  END IF;
  IF v_actor.role = 'admin' AND v_target.role = 'admin' THEN
    RAISE EXCEPTION 'Only an owner may deactivate an admin' USING errcode='42501';
  END IF;
  IF v_actor.role = 'manager' AND v_target.role NOT IN ('staff','team_lead') THEN
    RAISE EXCEPTION 'Manager cannot deactivate this staff member' USING errcode='42501';
  END IF;

  UPDATE public.staff
  SET is_active = false,
      deactivated_at = now(),
      deactivated_by = v_actor.id,
      deactivation_reason = nullif(trim(coalesce(p_reason,'')), ''),
      updated_at = now()
  WHERE id = v_target.id
  RETURNING * INTO v_result;

  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.reactivate_staff(
  p_staff_id uuid
) RETURNS public.staff
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_target public.staff%ROWTYPE;
  v_target_business_id uuid;
  v_actor_count integer;
  v_result public.staff%ROWTYPE;
BEGIN
  SELECT t.business_id INTO v_target_business_id
  FROM public.staff t
  WHERE t.id = p_staff_id;

  IF v_target_business_id IS NULL THEN
    RAISE EXCEPTION 'Staff member not found' USING errcode='P0002';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count = 0 THEN
    RAISE EXCEPTION 'Staff member not found' USING errcode='P0002';
  END IF;
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Ambiguous actor membership in target business' USING errcode='42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_actor.id IS NULL OR v_actor.role NOT IN ('owner','admin','manager') THEN
    RAISE EXCEPTION 'Not authorized' USING errcode='42501';
  END IF;

  SELECT * INTO v_target
  FROM public.staff t
  WHERE t.id = p_staff_id
    AND t.business_id = v_target_business_id
  FOR UPDATE;

  IF v_target.id IS NULL THEN
    RAISE EXCEPTION 'Staff member not found' USING errcode='P0002';
  END IF;
  IF v_target.role = 'owner' AND v_actor.role <> 'owner' THEN
    RAISE EXCEPTION 'Only an owner may reactivate an owner' USING errcode='42501';
  END IF;
  IF v_target.role = 'admin' AND v_actor.role <> 'owner' THEN
    RAISE EXCEPTION 'Only an owner may reactivate an admin' USING errcode='42501';
  END IF;
  IF v_actor.role = 'manager' AND v_target.role NOT IN ('staff','team_lead') THEN
    RAISE EXCEPTION 'Manager cannot reactivate this staff member' USING errcode='42501';
  END IF;

  UPDATE public.staff
  SET is_active = true,
      deactivated_at = null,
      deactivated_by = null,
      deactivation_reason = null,
      updated_at = now()
  WHERE id = v_target.id
  RETURNING * INTO v_result;

  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.deactivate_staff(uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.deactivate_staff(uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.reactivate_staff(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reactivate_staff(uuid) TO authenticated;

DO $verify$
DECLARE
  v_deactivate text;
  v_reactivate text;
BEGIN
  SELECT pg_get_functiondef('public.deactivate_staff(uuid,text)'::regprocedure)
    INTO v_deactivate;
  SELECT pg_get_functiondef('public.reactivate_staff(uuid)'::regprocedure)
    INTO v_reactivate;

  IF position('BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_deactivate)) = 0
     OR position('BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_reactivate)) = 0 THEN
    RAISE EXCEPTION 'staff lifecycle actor lookup is not scoped to the target business';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.deactivate_staff(uuid,text)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.reactivate_staff(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.deactivate_staff(uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.reactivate_staff(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated staff lifecycle execute grants were lost';
  END IF;
END
$verify$;

COMMIT;
