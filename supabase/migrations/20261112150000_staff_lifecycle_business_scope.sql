-- Resolve staff-lifecycle authority inside the target member's business.
-- A multi-business actor must not be authorized by an arbitrary membership row.
CREATE OR REPLACE FUNCTION public.deactivate_staff(
  p_staff_id uuid,
  p_reason text DEFAULT NULL
)
RETURNS public.staff
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_target public.staff%ROWTYPE;
  v_result public.staff%ROWTYPE;
BEGIN
  SELECT * INTO v_target
  FROM public.staff
  WHERE id = p_staff_id
  FOR UPDATE;

  IF v_target.id IS NULL THEN
    RAISE EXCEPTION 'Staff member not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target.business_id
    AND COALESCE(s.is_active, s.active, true) = true
    AND COALESCE(s.active, s.is_active, true) = true
  LIMIT 1;

  IF v_actor.id IS NULL
     OR v_actor.role NOT IN ('owner','admin','manager') THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF v_target.id = v_actor.id THEN
    RAISE EXCEPTION 'Cannot deactivate yourself' USING ERRCODE = 'P0001';
  END IF;
  IF v_target.role = 'owner' THEN
    RAISE EXCEPTION 'Only an owner may deactivate an owner' USING ERRCODE = '42501';
  END IF;
  IF v_actor.role = 'admin' AND v_target.role = 'admin' THEN
    RAISE EXCEPTION 'Only an owner may deactivate an admin' USING ERRCODE = '42501';
  END IF;
  IF v_actor.role = 'manager' AND v_target.role NOT IN ('staff','team_lead') THEN
    RAISE EXCEPTION 'Manager cannot deactivate this staff member' USING ERRCODE = '42501';
  END IF;

  UPDATE public.staff
  SET is_active = false,
      active = false,
      deactivated_at = now(),
      deactivated_by = v_actor.id,
      deactivation_reason = nullif(trim(coalesce(p_reason,'')), ''),
      updated_at = now()
  WHERE id = v_target.id
  RETURNING * INTO v_result;

  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.reactivate_staff(p_staff_id uuid)
RETURNS public.staff
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_target public.staff%ROWTYPE;
  v_result public.staff%ROWTYPE;
BEGIN
  SELECT * INTO v_target
  FROM public.staff
  WHERE id = p_staff_id
  FOR UPDATE;

  IF v_target.id IS NULL THEN
    RAISE EXCEPTION 'Staff member not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target.business_id
    AND COALESCE(s.is_active, s.active, true) = true
    AND COALESCE(s.active, s.is_active, true) = true
  LIMIT 1;

  IF v_actor.id IS NULL
     OR v_actor.role NOT IN ('owner','admin','manager') THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF COALESCE(v_target.is_active, v_target.active, true) THEN
    RAISE EXCEPTION 'Staff member is already active' USING ERRCODE = 'P0001';
  END IF;
  IF v_target.role = 'owner' AND v_actor.role <> 'owner' THEN
    RAISE EXCEPTION 'Only an owner may reactivate an owner' USING ERRCODE = '42501';
  END IF;
  IF v_target.role = 'admin' AND v_actor.role <> 'owner' THEN
    RAISE EXCEPTION 'Only an owner may reactivate an admin' USING ERRCODE = '42501';
  END IF;
  IF v_actor.role = 'manager' AND v_target.role NOT IN ('staff','team_lead') THEN
    RAISE EXCEPTION 'Manager cannot reactivate this staff member' USING ERRCODE = '42501';
  END IF;

  UPDATE public.staff
  SET is_active = true,
      active = true,
      deactivated_at = null,
      deactivated_by = null,
      deactivation_reason = null,
      updated_at = now()
  WHERE id = v_target.id
  RETURNING * INTO v_result;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.deactivate_staff(uuid,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.deactivate_staff(uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.reactivate_staff(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.reactivate_staff(uuid) TO authenticated;
