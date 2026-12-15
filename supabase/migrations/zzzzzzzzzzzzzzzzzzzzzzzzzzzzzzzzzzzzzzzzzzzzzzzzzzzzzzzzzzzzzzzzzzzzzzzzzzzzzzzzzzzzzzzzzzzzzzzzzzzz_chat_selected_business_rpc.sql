-- Multi-business chat actions must use the workspace the user selected.
-- Legacy no-business RPC signatures remain for compatibility, but fail closed
-- when the caller has more than one active direct staff membership.

CREATE OR REPLACE FUNCTION public.create_direct_channel(
  p_business_id uuid,
  p_other_staff_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_me_count integer;
  v_me_id uuid;
  v_other_count integer;
  v_other_id uuid;
  v_me public.staff;
  v_other public.staff;
  v_name text;
  v_channel_id uuid;
BEGIN
  IF auth.uid() IS NULL OR p_business_id IS NULL OR p_other_staff_id IS NULL THEN
    RAISE EXCEPTION 'Authenticated user, business and recipient are required'
      USING ERRCODE = '42501';
  END IF;

  SELECT count(*), (array_agg(s.id))[1]
    INTO v_me_count, v_me_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);

  IF v_me_count <> 1 THEN
    RAISE EXCEPTION 'Exactly one active staff membership in the selected business is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_me FROM public.staff WHERE id = v_me_id;

  SELECT count(*), (array_agg(s.id))[1]
    INTO v_other_count, v_other_id
  FROM public.staff s
  WHERE s.id = p_other_staff_id
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);

  IF v_other_count <> 1 OR v_other_id = v_me_id THEN
    RAISE EXCEPTION 'Direct-message recipient is not an active member of the selected business'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_other FROM public.staff WHERE id = v_other_id;
  v_name := 'dm:' || least(v_me.id::text, v_other.id::text) || ':' ||
    greatest(v_me.id::text, v_other.id::text);

  SELECT c.id INTO v_channel_id
  FROM public.channels c
  WHERE c.business_id = p_business_id
    AND c.name = v_name
    AND c.type = 'direct'
  LIMIT 1;

  IF v_channel_id IS NULL THEN
    INSERT INTO public.channels (business_id, name, description, type, created_by)
    VALUES (
      p_business_id, v_name,
      COALESCE(v_other.full_name, v_other.name, 'Direct message'),
      'direct', v_me.id
    )
    RETURNING id INTO v_channel_id;
  END IF;

  INSERT INTO public.channel_members (channel_id, staff_id, role)
  VALUES (v_channel_id, v_me.id, 'owner')
  ON CONFLICT (channel_id, staff_id) DO NOTHING;

  INSERT INTO public.channel_members (channel_id, staff_id, role)
  VALUES (v_channel_id, v_other.id, 'member')
  ON CONFLICT (channel_id, staff_id) DO NOTHING;

  RETURN v_channel_id;
END;
$function$;

-- Keep the old signature working for single-business users. It must never
-- choose an arbitrary staff row for a multi-business user.
CREATE OR REPLACE FUNCTION public.create_direct_channel(p_other_staff_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_membership_count integer;
  v_business_id uuid;
BEGIN
  SELECT count(*), (array_agg(s.business_id))[1]
    INTO v_membership_count, v_business_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);

  IF v_membership_count <> 1 THEN
    RAISE EXCEPTION 'Explicit business selection is required'
      USING ERRCODE = '42501';
  END IF;

  RETURN public.create_direct_channel(v_business_id, p_other_staff_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.join_channel(
  p_channel_id uuid,
  p_business_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_staff_count integer;
  v_staff_id uuid;
BEGIN
  IF auth.uid() IS NULL OR p_channel_id IS NULL OR p_business_id IS NULL THEN
    RAISE EXCEPTION 'Authenticated user, channel and business are required'
      USING ERRCODE = '42501';
  END IF;

  SELECT count(*), (array_agg(s.id))[1]
    INTO v_staff_count, v_staff_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);

  IF v_staff_count <> 1 THEN
    RAISE EXCEPTION 'Exactly one active staff membership in the selected business is required'
      USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.channels c
    WHERE c.id = p_channel_id
      AND c.business_id = p_business_id
      AND c.type = 'public'
  ) THEN
    RAISE EXCEPTION 'Only public channels in the selected business can be joined'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.channel_members (channel_id, staff_id)
  VALUES (p_channel_id, v_staff_id)
  ON CONFLICT (channel_id, staff_id) DO NOTHING;
END;
$function$;

-- Compatibility wrapper: safe only when the caller has exactly one active
-- staff identity across the account.
CREATE OR REPLACE FUNCTION public.join_channel(p_channel_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_membership_count integer;
  v_staff_id uuid;
  v_business_id uuid;
BEGIN
  SELECT count(*), (array_agg(s.id))[1], (array_agg(s.business_id))[1]
    INTO v_membership_count, v_staff_id, v_business_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);

  IF v_membership_count <> 1 THEN
    RAISE EXCEPTION 'Explicit business selection is required'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public.join_channel(p_channel_id, v_business_id);
END;
$function$;

REVOKE ALL ON FUNCTION public.create_direct_channel(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_direct_channel(uuid, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.join_channel(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.join_channel(uuid, uuid) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.create_direct_channel(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_direct_channel(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.join_channel(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.join_channel(uuid, uuid) TO authenticated;
