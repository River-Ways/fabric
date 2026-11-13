-- Chat membership must be resolved inside the channel's business.
-- The legacy no-argument RPC returned channels across every membership and
-- scalar staff subqueries failed for users with multiple subsidiaries.

CREATE OR REPLACE FUNCTION public.get_my_channels()
RETURNS TABLE (
  id uuid,
  business_id uuid,
  name text,
  description text,
  type text,
  created_by uuid,
  created_at timestamptz
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT DISTINCT
    c.id, c.business_id, c.name, c.description, c.type, c.created_by, c.created_at
  FROM public.channels c
  JOIN public.staff s
    ON s.business_id = c.business_id
   AND s.user_id = auth.uid()
   AND s.is_active IS TRUE
  LEFT JOIN public.channel_members cm
    ON cm.channel_id = c.id
   AND cm.staff_id = s.id
  WHERE auth.uid() IS NOT NULL
    AND (c.type = 'public' OR cm.staff_id IS NOT NULL)
  ORDER BY c.created_at ASC;
$function$;

DROP FUNCTION IF EXISTS public.get_my_channels(uuid);

CREATE OR REPLACE FUNCTION public.get_my_channels(p_business_id uuid)
RETURNS TABLE (
  id uuid,
  business_id uuid,
  name text,
  description text,
  type text,
  unread_count bigint,
  last_message_at timestamptz
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_membership_count bigint;
  v_staff_id uuid;
BEGIN
  IF auth.uid() IS NULL OR p_business_id IS NULL THEN
    RAISE EXCEPTION 'Active authenticated business context is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT count(*) INTO v_membership_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND s.is_active IS TRUE;

  IF v_membership_count <> 1 THEN
    RAISE EXCEPTION 'Exactly one active membership is required for this business'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.id INTO v_staff_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND s.is_active IS TRUE;

  RETURN QUERY
  SELECT
    c.id,
    c.business_id,
    c.name,
    c.description,
    c.type,
    CASE WHEN cm.staff_id IS NULL THEN 0 ELSE COALESCE(unread.unread_count, 0)::bigint END,
    latest.last_message_at
  FROM public.channels c
  LEFT JOIN public.channel_members cm
    ON cm.channel_id = c.id
   AND cm.staff_id = v_staff_id
  LEFT JOIN public.channel_reads cr
    ON cr.channel_id = c.id
   AND cr.staff_id = v_staff_id
  LEFT JOIN LATERAL (
    SELECT count(*)::bigint AS unread_count
    FROM public.messages m
    WHERE m.channel_id = c.id
      AND m.created_at > COALESCE(cr.last_read_at, '1970-01-01'::timestamptz)
      AND m.sender_id IS DISTINCT FROM v_staff_id
  ) unread ON true
  LEFT JOIN LATERAL (
    SELECT max(m.created_at) AS last_message_at
    FROM public.messages m
    WHERE m.channel_id = c.id
  ) latest ON true
  WHERE c.business_id = p_business_id
    AND (c.type = 'public' OR cm.staff_id IS NOT NULL)
  ORDER BY latest.last_message_at DESC NULLS LAST;
END;
$function$;

CREATE OR REPLACE FUNCTION public.join_channel(p_channel_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_business_id uuid;
  v_channel_type text;
  v_staff_id uuid;
  v_membership_count bigint;
BEGIN
  IF auth.uid() IS NULL OR p_channel_id IS NULL THEN
    RAISE EXCEPTION 'Authenticated channel membership is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT c.business_id, c.type
    INTO v_business_id, v_channel_type
  FROM public.channels c
  WHERE c.id = p_channel_id;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Channel not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT count(*) INTO v_membership_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND s.is_active IS TRUE;

  IF v_membership_count <> 1 THEN
    RAISE EXCEPTION 'Active membership in the channel business is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.id INTO v_staff_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND s.is_active IS TRUE;

  IF EXISTS (
    SELECT 1 FROM public.channel_members cm
    WHERE cm.channel_id = p_channel_id AND cm.staff_id = v_staff_id
  ) THEN
    RETURN;
  END IF;

  IF v_channel_type IS DISTINCT FROM 'public' THEN
    RAISE EXCEPTION 'Private and direct channels require an invitation'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.channel_members (channel_id, staff_id)
  VALUES (p_channel_id, v_staff_id)
  ON CONFLICT (channel_id, staff_id) DO NOTHING;
END;
$function$;

CREATE OR REPLACE FUNCTION public.leave_channel(p_channel_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_business_id uuid;
  v_staff_id uuid;
  v_membership_count bigint;
BEGIN
  IF auth.uid() IS NULL OR p_channel_id IS NULL THEN
    RAISE EXCEPTION 'Authenticated channel membership is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT c.business_id INTO v_business_id
  FROM public.channels c
  WHERE c.id = p_channel_id;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Channel not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT count(*) INTO v_membership_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND s.is_active IS TRUE;

  IF v_membership_count <> 1 THEN
    RAISE EXCEPTION 'Active membership in the channel business is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.id INTO v_staff_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND s.is_active IS TRUE;

  DELETE FROM public.channel_members cm
  WHERE cm.channel_id = p_channel_id
    AND cm.staff_id = v_staff_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_direct_channel(p_other_staff_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_me public.staff%rowtype;
  v_other public.staff%rowtype;
  v_business_id uuid;
  v_membership_count bigint;
  v_name text;
  v_channel_id uuid;
BEGIN
  IF auth.uid() IS NULL OR p_other_staff_id IS NULL THEN
    RAISE EXCEPTION 'Authenticated staff membership is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.id = p_other_staff_id
    AND s.is_active IS TRUE;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Invalid direct-message recipient'
      USING ERRCODE = '42501';
  END IF;

  SELECT count(*) INTO v_membership_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND s.is_active IS TRUE;

  IF v_membership_count <> 1 THEN
    RAISE EXCEPTION 'Active membership in the recipient business is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.* INTO v_me
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND s.is_active IS TRUE;

  SELECT s.* INTO v_other
  FROM public.staff s
  WHERE s.id = p_other_staff_id
    AND s.business_id = v_business_id
    AND s.is_active IS TRUE;

  IF v_me.id IS NULL OR v_other.id IS NULL OR v_other.id = v_me.id THEN
    RAISE EXCEPTION 'Invalid direct-message recipient'
      USING ERRCODE = '42501';
  END IF;

  v_name := 'dm:' || least(v_me.id::text, v_other.id::text) || ':' ||
            greatest(v_me.id::text, v_other.id::text);

  INSERT INTO public.channels (business_id, name, description, type, created_by)
  VALUES (v_business_id, v_name,
          COALESCE(v_other.full_name, v_other.name, 'Direct message'),
          'direct', v_me.id)
  ON CONFLICT (business_id, name) DO NOTHING;

  SELECT c.id INTO v_channel_id
  FROM public.channels c
  WHERE c.business_id = v_business_id AND c.name = v_name;

  INSERT INTO public.channel_members (channel_id, staff_id, role)
  VALUES (v_channel_id, v_me.id, 'owner')
  ON CONFLICT (channel_id, staff_id) DO NOTHING;

  INSERT INTO public.channel_members (channel_id, staff_id, role)
  VALUES (v_channel_id, v_other.id, 'member')
  ON CONFLICT (channel_id, staff_id) DO NOTHING;

  RETURN v_channel_id;
END;
$function$;

-- Audit attribution is caller-owned: a tenant member cannot write audit
-- records under another user's identity, even inside the same business.
CREATE OR REPLACE FUNCTION public.record_audit(
  p_business_id uuid,
  p_user_id uuid,
  p_action text,
  p_entity_type text,
  p_entity_id uuid,
  p_old_values jsonb DEFAULT NULL,
  p_new_values jsonb DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_changed_fields text[];
  v_log_id uuid;
BEGIN
  IF auth.uid() IS NULL
     OR p_user_id IS DISTINCT FROM auth.uid()
     OR p_business_id IS NULL THEN
    RAISE EXCEPTION 'Audit actor and business must match the authenticated session'
      USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = p_business_id
      AND s.is_active IS TRUE
  ) THEN
    RAISE EXCEPTION 'Active membership in the audit business is required'
      USING ERRCODE = '42501';
  END IF;

  IF p_old_values IS NOT NULL AND p_new_values IS NOT NULL THEN
    SELECT array_agg(k.key)
      INTO v_changed_fields
    FROM jsonb_object_keys(p_old_values) AS k(key)
    WHERE p_old_values ->> k.key IS DISTINCT FROM p_new_values ->> k.key;
  END IF;

  INSERT INTO public.audit_logs (
    business_id, user_id, action, entity_type, entity_id,
    old_values, new_values, changed_fields
  ) VALUES (
    p_business_id, p_user_id, p_action, p_entity_type, p_entity_id,
    p_old_values, p_new_values, v_changed_fields
  )
  RETURNING id INTO v_log_id;

  RETURN v_log_id;
END;
$function$;

-- Prevent a member from inserting another person's staff identity into
-- a channel. Public self-join is allowed; private/direct membership is created
-- only by the validated SECURITY DEFINER direct-message workflow.
DROP POLICY IF EXISTS "Channel members join" ON public.channel_members;
DROP POLICY IF EXISTS "Members can join as themselves" ON public.channel_members;
DROP POLICY IF EXISTS "Channel creators can add members" ON public.channel_members;
CREATE POLICY "Channel members join"
  ON public.channel_members FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.channels c
      JOIN public.staff s ON s.id = channel_members.staff_id
      WHERE c.id = channel_members.channel_id
        AND (c.type = 'public' OR c.created_by = s.id)
        AND s.user_id = auth.uid()
        AND s.business_id = c.business_id
        AND s.is_active IS TRUE
    )
  );

-- Replace scalar staff lookups that break for multi-business users and bind
-- every write to the sender's own membership in the channel's business.
DROP POLICY IF EXISTS "Channels update" ON public.channels;
CREATE POLICY "Channels update"
  ON public.channels FOR UPDATE
  USING (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = channels.created_by
        AND s.user_id = auth.uid()
        AND s.business_id = channels.business_id
        AND s.is_active IS TRUE
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = channels.created_by
        AND s.user_id = auth.uid()
        AND s.business_id = channels.business_id
        AND s.is_active IS TRUE
    )
  );

DROP POLICY IF EXISTS "Messages send" ON public.messages;
DROP POLICY IF EXISTS "Messages update own" ON public.messages;
DROP POLICY IF EXISTS messages_insert ON public.messages;
DROP POLICY IF EXISTS messages_update_own ON public.messages;
DROP POLICY IF EXISTS messages_delete ON public.messages;

CREATE POLICY messages_insert
  ON public.messages FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.staff s
      JOIN public.channels c ON c.id = messages.channel_id
      JOIN public.channel_members cm
        ON cm.channel_id = c.id AND cm.staff_id = s.id
      WHERE s.id = messages.sender_id
        AND s.user_id = auth.uid()
        AND s.business_id = c.business_id
        AND s.is_active IS TRUE
    )
  );

CREATE POLICY messages_update_own
  ON public.messages FOR UPDATE
  USING (
    EXISTS (
      SELECT 1
      FROM public.staff s
      JOIN public.channels c ON c.id = messages.channel_id
      WHERE s.id = messages.sender_id
        AND s.user_id = auth.uid()
        AND s.business_id = c.business_id
        AND s.is_active IS TRUE
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.staff s
      JOIN public.channels c ON c.id = messages.channel_id
      WHERE s.id = messages.sender_id
        AND s.user_id = auth.uid()
        AND s.business_id = c.business_id
        AND s.is_active IS TRUE
    )
  );

CREATE POLICY messages_delete
  ON public.messages FOR DELETE
  USING (
    EXISTS (
      SELECT 1
      FROM public.staff s
      JOIN public.channels c ON c.id = messages.channel_id
      WHERE s.id = messages.sender_id
        AND s.user_id = auth.uid()
        AND s.business_id = c.business_id
        AND s.is_active IS TRUE
    )
    OR EXISTS (
      SELECT 1 FROM public.channels c
      WHERE c.id = messages.channel_id
        AND public.has_business_role(c.business_id, ARRAY['owner', 'admin', 'manager'])
    )
  );

DROP POLICY IF EXISTS "Reactions add" ON public.message_reactions;
DROP POLICY IF EXISTS message_reactions_insert ON public.message_reactions;
CREATE POLICY message_reactions_insert
  ON public.message_reactions FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.staff s
      JOIN public.messages m ON m.id = message_reactions.message_id
      JOIN public.channels c ON c.id = m.channel_id
      JOIN public.channel_members cm
        ON cm.channel_id = c.id AND cm.staff_id = s.id
      WHERE s.id = message_reactions.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = c.business_id
        AND s.is_active IS TRUE
    )
  );

DROP POLICY IF EXISTS "Channel reads own" ON public.channel_reads;
CREATE POLICY "Channel reads own"
  ON public.channel_reads FOR ALL
  USING (
    EXISTS (
      SELECT 1
      FROM public.staff s
      JOIN public.channels c ON c.id = channel_reads.channel_id
      WHERE s.id = channel_reads.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = c.business_id
        AND s.is_active IS TRUE
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.staff s
      JOIN public.channels c ON c.id = channel_reads.channel_id
      WHERE s.id = channel_reads.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = c.business_id
        AND s.is_active IS TRUE
    )
  );

REVOKE ALL ON FUNCTION public.record_audit(uuid, uuid, text, text, uuid, jsonb, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_audit(uuid, uuid, text, text, uuid, jsonb, jsonb) TO authenticated;
REVOKE ALL ON FUNCTION public.get_my_channels() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_my_channels(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.join_channel(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.leave_channel(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_direct_channel(uuid) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.get_my_channels() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_channels(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.join_channel(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.leave_channel(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_direct_channel(uuid) TO authenticated;
