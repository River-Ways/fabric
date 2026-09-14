CREATE OR REPLACE FUNCTION public.set_member_kind(p_staff_id uuid, p_member_kind text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_caller public.staff%ROWTYPE;
  v_target public.staff%ROWTYPE;
BEGIN
  IF p_member_kind NOT IN ('owner', 'staff', 'consultant', 'vendor', 'expert', 'partner') THEN
    RAISE EXCEPTION 'Invalid member kind.' USING ERRCODE = '23514';
  END IF;
  SELECT * INTO v_caller FROM public.staff s
  WHERE s.user_id = auth.uid() AND COALESCE(s.is_active, s.active, true) LIMIT 1;
  IF NOT FOUND OR v_caller.role NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Only owners/admins can change a member kind.' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO v_target FROM public.staff s
  WHERE s.id = p_staff_id AND s.business_id = v_caller.business_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Member not found in your business.' USING ERRCODE = '42501';
  END IF;
  IF p_member_kind = 'owner' AND v_caller.role <> 'owner' THEN
    RAISE EXCEPTION 'Only an owner can grant owner member kind.' USING ERRCODE = '42501';
  END IF;
  IF v_target.member_kind = 'owner' AND p_member_kind <> 'owner' AND v_caller.role <> 'owner' THEN
    RAISE EXCEPTION 'Only an owner can remove owner member kind.' USING ERRCODE = '42501';
  END IF;
  IF p_member_kind <> 'owner' AND v_target.member_kind = 'owner' THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.staff
      WHERE business_id = v_caller.business_id
        AND member_kind = 'owner'
        AND id <> p_staff_id
        AND COALESCE(is_active, active, true)
    ) THEN
      RAISE EXCEPTION 'A business must always have at least one active owner.' USING ERRCODE = '23514';
    END IF;
  END IF;
  UPDATE public.staff SET member_kind = p_member_kind, updated_at = now()
  WHERE id = p_staff_id AND business_id = v_caller.business_id;
  RETURN TRUE;
END
$function$;

REVOKE ALL ON FUNCTION public.set_member_kind(uuid,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.set_member_kind(uuid,text) TO authenticated;
