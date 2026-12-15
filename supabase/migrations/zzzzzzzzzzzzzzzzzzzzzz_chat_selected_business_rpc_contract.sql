-- Align chat RPC signatures with the selected-business frontend contract.
-- Both RPCs require an explicit business id and resolve the caller's staff row
-- inside that tenant; neither may infer an ambient/first membership.

CREATE OR REPLACE FUNCTION public.join_channel(
  p_channel_id uuid,
  p_business_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path TO 'public', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_staff_id uuid;
  v_staff_count integer;
  v_channel_type text;
  v_is_member boolean;
BEGIN
  IF auth.uid() IS NULL OR p_business_id IS NULL OR p_channel_id IS NULL THEN
    RAISE EXCEPTION 'Authenticated user, business and channel are required'
      USING ERRCODE = '42501';
  END IF;

  SELECT count(*) INTO v_staff_count
  FROM public.staff s
  WHERE s.user_id = (SELECT auth.uid())
    AND s.business_id = p_business_id
    AND s.active IS NOT FALSE
    AND s.is_active IS NOT FALSE;
  IF v_staff_count <> 1 THEN
    RAISE EXCEPTION 'Selected business membership is missing or ambiguous'
      USING ERRCODE = '42501';
  END IF;
  SELECT s.id INTO v_staff_id
  FROM public.staff s
  WHERE s.user_id = (SELECT auth.uid())
    AND s.business_id = p_business_id
    AND s.active IS NOT FALSE
    AND s.is_active IS NOT FALSE;

  SELECT c.type INTO v_channel_type
  FROM public.channels c
  WHERE c.id = p_channel_id
    AND c.business_id = p_business_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Channel is not available in the selected business'
      USING ERRCODE = '42501';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM public.channel_members cm
    WHERE cm.channel_id = p_channel_id AND cm.staff_id = v_staff_id
  ) INTO v_is_member;

  -- Existing private/direct members may open their channel; only public
  -- channels permit self-service membership creation.
  IF v_is_member THEN
    RETURN;
  END IF;
  IF v_channel_type <> 'public' THEN
    RAISE EXCEPTION 'Private and direct channels require an invitation'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.channel_members (channel_id, staff_id, user_id, role)
  VALUES (p_channel_id, v_staff_id, (SELECT auth.uid()), 'member')
  ON CONFLICT (channel_id, staff_id) DO NOTHING;
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_direct_channel(
  p_business_id uuid,
  p_other_staff_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path TO 'public', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_me_id uuid;
  v_other public.staff%ROWTYPE;
  v_name text;
  v_channel_id uuid;
  v_staff_count integer;
BEGIN
  IF auth.uid() IS NULL OR p_business_id IS NULL OR p_other_staff_id IS NULL THEN
    RAISE EXCEPTION 'Authenticated user, business and recipient are required'
      USING ERRCODE = '42501';
  END IF;

  SELECT count(*) INTO v_staff_count
  FROM public.staff s
  WHERE s.user_id = (SELECT auth.uid())
    AND s.business_id = p_business_id
    AND s.active IS NOT FALSE
    AND s.is_active IS NOT FALSE;
  IF v_staff_count <> 1 THEN
    RAISE EXCEPTION 'Selected business membership is missing or ambiguous'
      USING ERRCODE = '42501';
  END IF;
  SELECT s.id INTO v_me_id
  FROM public.staff s
  WHERE s.user_id = (SELECT auth.uid())
    AND s.business_id = p_business_id
    AND s.active IS NOT FALSE
    AND s.is_active IS NOT FALSE;

  SELECT count(*) INTO v_staff_count
  FROM public.staff s
  WHERE s.id = p_other_staff_id
    AND s.business_id = p_business_id
    AND s.active IS NOT FALSE
    AND s.is_active IS NOT FALSE;
  IF v_staff_count <> 1 THEN
    RAISE EXCEPTION 'Direct-message recipient is unavailable in this business'
      USING ERRCODE = '42501';
  END IF;
  SELECT s.* INTO v_other
  FROM public.staff s
  WHERE s.id = p_other_staff_id
    AND s.business_id = p_business_id
    AND s.active IS NOT FALSE
    AND s.is_active IS NOT FALSE;

  IF v_other.id = v_me_id THEN
    RAISE EXCEPTION 'A direct message requires another staff member'
      USING ERRCODE = '22023';
  END IF;

  v_name := 'dm:' || least(v_me_id::text, v_other.id::text)
    || ':' || greatest(v_me_id::text, v_other.id::text);

  SELECT c.id INTO v_channel_id
  FROM public.channels c
  WHERE c.business_id = p_business_id AND c.name = v_name;

  IF v_channel_id IS NULL THEN
    INSERT INTO public.channels (business_id, name, description, type, created_by, is_private)
    VALUES (
      p_business_id,
      v_name,
      coalesce(v_other.full_name, v_other.name, 'Direct message'),
      'direct',
      v_me_id,
      true
    )
    ON CONFLICT (business_id, name) DO UPDATE SET name = EXCLUDED.name
    RETURNING id INTO v_channel_id;
  END IF;

  INSERT INTO public.channel_members (channel_id, staff_id, user_id, role)
  VALUES (v_channel_id, v_me_id, (SELECT auth.uid()), 'owner')
  ON CONFLICT (channel_id, staff_id) DO NOTHING;

  INSERT INTO public.channel_members (channel_id, staff_id, user_id, role)
  VALUES (v_channel_id, v_other.id, v_other.user_id, 'member')
  ON CONFLICT (channel_id, staff_id) DO NOTHING;

  RETURN v_channel_id;
END;
$function$;

-- Remove the legacy ambient-business RPC contracts; the UI now always sends
-- the selected business explicitly.
DROP FUNCTION IF EXISTS public.join_channel(uuid);
DROP FUNCTION IF EXISTS public.create_direct_channel(uuid);

REVOKE ALL ON FUNCTION public.join_channel(uuid, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_direct_channel(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.join_channel(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_direct_channel(uuid, uuid) TO authenticated;

DO $verify$
BEGIN
  IF to_regprocedure('public.join_channel(uuid,uuid)') IS NULL
     OR to_regprocedure('public.create_direct_channel(uuid,uuid)') IS NULL THEN
    RAISE EXCEPTION 'selected-business chat RPC signatures were not installed';
  END IF;
  IF to_regprocedure('public.join_channel(uuid)') IS NOT NULL
     OR to_regprocedure('public.create_direct_channel(uuid)') IS NOT NULL THEN
    RAISE EXCEPTION 'legacy ambient-business chat RPC signature remains';
  END IF;
END
$verify$;
