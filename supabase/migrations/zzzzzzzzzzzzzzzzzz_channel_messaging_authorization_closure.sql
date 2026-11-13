-- Close the channel/messaging authorization gaps and repair the recursion that
-- currently breaks the whole channel feature.
--
-- Defects found in the live schema (all reproduced against the test database):
--
--  1. INFINITE RECURSION. `channels` SELECT "Channel members can view channels"
--     reads `channel_members`; `channel_members` SELECT "Channel members visible"
--     reads `channels`. Selecting from either table as `authenticated` raises
--     "infinite recursion detected in policy for relation". `messages` SELECT
--     reads `channel_members`, so it recurses too. The channel/messaging feature
--     is therefore unusable for real users.
--
--  2. PRIVATE CHANNEL LEAK. `channels` has three membership-only SELECT policies
--     ("Members can view channels", "Staff can view business channels" -- both
--     `business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid())`)
--     and one that admits every public channel. `channels.type` allows
--     public/private/direct and `is_private` exists, but the permissive policies
--     are OR'd together, so any business member can read private and direct
--     channels and their membership rows.
--
--  3. FORGED MESSAGE SENDER. `messages` INSERT only checked
--     `sender_id = (SELECT staff.id ... WHERE user_id = auth.uid())` with no
--     channel check, so a user could post into any channel id in any business.
--
--  4. BROKEN DELETE. `messages` has no DELETE policy at all, so
--     `Chat.tsx`'s `delete()` silently affects 0 rows.
--
--  5. REACTION IMPERSONATION. `message_reactions` INSERT checked only
--     `staff_id = auth.uid()'s staff`, with no check that the reactor can see the
--     message's channel.
--
-- Fix: one SECURITY DEFINER access rule, used by every policy, so no policy ever
-- reads another RLS-protected table and no cycle can form. Public channels stay
-- business-wide; private/direct channels become membership-only.

-- ---------- authoritative channel access rule ----------
-- SECURITY DEFINER: reads channels/channel_members directly, bypassing RLS, so
-- policies that call it cannot recurse. Delegates the membership tests to the
-- existing is_channel_member()/is_business_member() helpers.
CREATE OR REPLACE FUNCTION public.can_access_channel(p_channel_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.channels c
    WHERE c.id = p_channel_id
      AND (
        public.is_channel_member(c.id)
        OR (c.type = 'public' AND public.is_business_member(c.business_id))
      )
  );
$function$;

CREATE OR REPLACE FUNCTION public.can_react_to_message(p_message_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.messages m
    WHERE m.id = p_message_id
      AND public.can_access_channel(m.channel_id)
  );
$function$;

REVOKE ALL ON FUNCTION public.can_access_channel(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.can_react_to_message(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.can_access_channel(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_react_to_message(uuid) TO authenticated;

-- ---------- channels ----------
-- Drop the recursion source and the three membership-only SELECT policies.
DROP POLICY IF EXISTS "Channel members can view channels" ON public.channels;
DROP POLICY IF EXISTS "Members can view channels" ON public.channels;
DROP POLICY IF EXISTS "Staff can view business channels" ON public.channels;
DROP POLICY IF EXISTS "Channels visible to members" ON public.channels;

CREATE POLICY channels_select ON public.channels
  FOR SELECT
  USING (public.can_access_channel(id));

-- ---------- channel_members ----------
-- Stop reading `channels` from a policy (that was the other half of the cycle).
DROP POLICY IF EXISTS "Channel members visible" ON public.channel_members;

CREATE POLICY channel_members_select ON public.channel_members
  FOR SELECT
  USING (public.can_access_channel(channel_id));

-- ---------- messages ----------
DROP POLICY IF EXISTS "Messages visible" ON public.messages;
DROP POLICY IF EXISTS "Messages send" ON public.messages;
DROP POLICY IF EXISTS "Messages update own" ON public.messages;
DROP POLICY IF EXISTS messages_insert ON public.messages;
DROP POLICY IF EXISTS messages_update_own ON public.messages;
DROP POLICY IF EXISTS messages_delete ON public.messages;

CREATE POLICY messages_select ON public.messages
  FOR SELECT
  USING (public.can_access_channel(channel_id));

-- Posting requires access to the channel *and* authorship as yourself.
CREATE POLICY messages_insert ON public.messages
  FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.staff s
      JOIN public.channels c ON c.id = messages.channel_id
      WHERE s.id = messages.sender_id
        AND s.user_id = (SELECT auth.uid())
        AND s.business_id = c.business_id
        AND s.is_active IS TRUE
    )
    AND public.can_access_channel(channel_id)
  );

CREATE POLICY messages_update_own ON public.messages
  FOR UPDATE
  USING (
    EXISTS (
      SELECT 1
      FROM public.staff s
      JOIN public.channels c ON c.id = messages.channel_id
      WHERE s.id = messages.sender_id
        AND s.user_id = (SELECT auth.uid())
        AND s.business_id = c.business_id
        AND s.is_active IS TRUE
    )
    AND public.can_access_channel(channel_id)
  );

-- Delete: your own message, or an owner/admin/manager of the channel's business.
-- `messages` had no DELETE policy at all, so delete was silently a no-op.
CREATE POLICY messages_delete ON public.messages
  FOR DELETE
  USING (
    public.can_access_channel(channel_id)
    AND (
      EXISTS (
        SELECT 1
        FROM public.staff s
        JOIN public.channels c ON c.id = messages.channel_id
        WHERE s.id = messages.sender_id
          AND s.user_id = (SELECT auth.uid())
          AND s.business_id = c.business_id
          AND s.is_active IS TRUE
      )
      OR EXISTS (
        SELECT 1 FROM public.channels c
        WHERE c.id = messages.channel_id
          AND public.has_business_role(c.business_id, ARRAY['owner', 'admin', 'manager'])
      )
    )
  );

-- ---------- message_reactions ----------
DROP POLICY IF EXISTS "Reactions add" ON public.message_reactions;
DROP POLICY IF EXISTS "Reactions visible" ON public.message_reactions;
DROP POLICY IF EXISTS message_reactions_insert ON public.message_reactions;
DROP POLICY IF EXISTS message_reactions_select ON public.message_reactions;

CREATE POLICY message_reactions_insert ON public.message_reactions
  FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.staff s
      JOIN public.messages m ON m.id = message_reactions.message_id
      JOIN public.channels c ON c.id = m.channel_id
      WHERE s.id = message_reactions.staff_id
        AND s.user_id = (SELECT auth.uid())
        AND s.business_id = c.business_id
        AND s.is_active IS TRUE
    )
    AND public.can_react_to_message(message_id)
  );

CREATE POLICY message_reactions_select ON public.message_reactions
  FOR SELECT
  USING (public.can_react_to_message(message_id));

-- ---------- verify ----------
DO $verify$
DECLARE
  v_n integer;
BEGIN
  -- The recursion sources must be gone.
  IF EXISTS (
    SELECT 1 FROM pg_policies
     WHERE schemaname = 'public'
       AND ((tablename = 'channels' AND policyname IN
              ('Channel members can view channels','Members can view channels',
               'Staff can view business channels','Channels visible to members'))
         OR (tablename = 'channel_members' AND policyname = 'Channel members visible'))
  ) THEN
    RAISE EXCEPTION 'a recursion-causing channel policy is still present';
  END IF;

  SELECT count(*) INTO v_n FROM pg_policies
   WHERE schemaname = 'public' AND tablename = 'channels' AND cmd = 'SELECT';
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'expected exactly 1 channels SELECT policy, found %', v_n;
  END IF;

  SELECT count(*) INTO v_n FROM pg_policies
   WHERE schemaname = 'public' AND tablename = 'messages' AND cmd = 'DELETE';
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'expected exactly 1 messages DELETE policy, found %', v_n;
  END IF;

  -- Both access rules must exist and be SECURITY DEFINER (the property that
  -- breaks the cycle).
  SELECT count(*) INTO v_n FROM pg_proc
   WHERE proname IN ('can_access_channel','can_react_to_message')
     AND prosecdef;
  IF v_n <> 2 THEN
    RAISE EXCEPTION 'channel access helpers missing or not SECURITY DEFINER (% found)', v_n;
  END IF;
END
$verify$;
