-- Create private group conversations as one authorized, atomic operation.
-- Internal DMs and group conversations share the canonical channels/messages model.
CREATE OR REPLACE FUNCTION public.create_private_channel(
  p_name text,
  p_member_ids uuid[]
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_me public.staff%ROWTYPE;
  v_channel_id uuid;
  v_channel_name text;
BEGIN
  SELECT *
    INTO v_me
    FROM public.staff
   WHERE user_id = (SELECT auth.uid())
     AND is_active = true
   LIMIT 1;

  IF v_me.id IS NULL THEN
    RAISE EXCEPTION 'An active staff membership is required.'
      USING ERRCODE = '42501';
  END IF;

  v_channel_name := lower(regexp_replace(trim(COALESCE(p_name, '')), '[^a-zA-Z0-9_-]+', '-', 'g'));
  IF length(v_channel_name) < 2 OR length(v_channel_name) > 60 THEN
    RAISE EXCEPTION 'Group name must contain 2 to 60 valid characters.'
      USING ERRCODE = '22023';
  END IF;

  IF COALESCE(cardinality(p_member_ids), 0) = 0
     OR NOT EXISTS (
       SELECT 1 FROM unnest(p_member_ids) AS requested(member_id)
        WHERE requested.member_id <> v_me.id
     ) THEN
    RAISE EXCEPTION 'Select at least one other active member.'
      USING ERRCODE = '22023';
  END IF;

  -- Validate every requested member before creating any data. Do not trust
  -- client-side business IDs or the member picker as an authorization check.
  IF EXISTS (
    SELECT 1
      FROM unnest(p_member_ids) AS requested(member_id)
      LEFT JOIN public.staff AS s
        ON s.id = requested.member_id
       AND s.business_id = v_me.business_id
       AND s.is_active = true
       AND s.user_id IS NOT NULL
     WHERE s.id IS NULL
  ) THEN
    RAISE EXCEPTION 'Every group member must be active in your business.'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.channels (business_id, name, description, type, is_private, created_by)
  VALUES (v_me.business_id, v_channel_name, 'Private group conversation', 'private', true, v_me.id)
  RETURNING id INTO v_channel_id;

  -- Add the creator first. This gives the caller access to the new private
  -- channel before the creator-membership policy adds the other participants.
  INSERT INTO public.channel_members (channel_id, staff_id, user_id, role)
  VALUES (v_channel_id, v_me.id, v_me.user_id, 'owner')
  ON CONFLICT (channel_id, staff_id) DO NOTHING;

  INSERT INTO public.channel_members (channel_id, staff_id, user_id, role)
  SELECT v_channel_id, s.id, s.user_id, 'member'
    FROM (
      SELECT DISTINCT requested.member_id
        FROM unnest(p_member_ids) AS requested(member_id)
    ) AS requested
    JOIN public.staff AS s ON s.id = requested.member_id
   WHERE s.business_id = v_me.business_id
     AND s.is_active = true
  ON CONFLICT (channel_id, staff_id) DO NOTHING;

  RETURN v_channel_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_private_channel(text, uuid[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_private_channel(text, uuid[]) TO authenticated;
