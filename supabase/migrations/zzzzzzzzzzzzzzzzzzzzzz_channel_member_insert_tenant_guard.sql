-- Prevent self-joining channels across tenants or into private/direct channels.
-- Also constrain creator invitations to active staff in the channel's business.
-- The prior permissive INSERT policies checked staff_id or created_by alone;
-- PostgreSQL ORs permissive policies, so either condition could admit a
-- cross-business membership row.

CREATE OR REPLACE FUNCTION public.can_join_public_channel(
  p_channel_id uuid,
  p_staff_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'auth', 'pg_temp'
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.channels c
    JOIN public.staff s
      ON s.id = p_staff_id
     AND s.user_id = (SELECT auth.uid())
     AND s.active IS NOT FALSE
     AND s.is_active IS NOT FALSE
     AND s.business_id = c.business_id
    WHERE c.id = p_channel_id
      AND c.type = 'public'
  );
$function$;

CREATE OR REPLACE FUNCTION public.can_add_channel_member(
  p_channel_id uuid,
  p_staff_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'auth', 'pg_temp'
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.channels c
    JOIN public.staff creator
      ON creator.id = c.created_by
     AND creator.user_id = (SELECT auth.uid())
     AND creator.active IS NOT FALSE
     AND creator.is_active IS NOT FALSE
     AND creator.business_id = c.business_id
    JOIN public.staff target
      ON target.id = p_staff_id
     AND target.business_id = c.business_id
     AND target.active IS NOT FALSE
     AND target.is_active IS NOT FALSE
    WHERE c.id = p_channel_id
  );
$function$;

REVOKE ALL ON FUNCTION public.can_join_public_channel(uuid, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_add_channel_member(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_join_public_channel(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_add_channel_member(uuid, uuid) TO authenticated;

DROP POLICY IF EXISTS "Channel members join" ON public.channel_members;
DROP POLICY IF EXISTS channel_members_insert_authorized ON public.channel_members;
DROP POLICY IF EXISTS "Members can join as themselves" ON public.channel_members;
DROP POLICY IF EXISTS "Channel creators can add members" ON public.channel_members;

CREATE POLICY channel_members_insert_authorized
  ON public.channel_members
  FOR INSERT TO authenticated
  WITH CHECK (
    public.can_join_public_channel(channel_id, staff_id)
    OR public.can_add_channel_member(channel_id, staff_id)
  );

DO $verify$
DECLARE
  v_n integer;
BEGIN
  SELECT count(*) INTO v_n
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'channel_members'
    AND cmd = 'INSERT';
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'expected exactly one channel_members INSERT policy, found %', v_n;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE proname = 'can_join_public_channel' AND prosecdef
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE proname = 'can_add_channel_member' AND prosecdef
  ) THEN
    RAISE EXCEPTION 'channel membership authorization helpers missing or not SECURITY DEFINER';
  END IF;
END
$verify$;
