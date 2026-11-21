-- Close the replay-exposed get_my_channels(uuid) SECURITY DEFINER overload.
-- The 998 definition trusts a caller-supplied user id and returns public channels
-- without restricting them to the caller's active business memberships.
-- Keep the signature for compatibility, but bind it to auth.uid() and the
-- canonical active-staff resolver. The no-argument frontend RPC is unchanged.

CREATE OR REPLACE FUNCTION public.get_my_channels(p_user_id UUID)
RETURNS TABLE (
  id UUID,
  business_id UUID,
  name TEXT,
  type TEXT,
  description TEXT,
  icon TEXT,
  color TEXT,
  is_private BOOLEAN,
  unread_count INTEGER
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $guard$
BEGIN
  -- Never allow a caller to select another user's channel identity.
  IF auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid() THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    c.id,
    c.business_id,
    c.name,
    c.type,
    c.description,
    c.icon,
    c.color,
    c.is_private,
    COALESCE(unread.unread_count, 0)::INTEGER AS unread_count
  FROM public.channels AS c
  LEFT JOIN public.channel_members AS cm
    ON cm.channel_id = c.id
   AND cm.user_id = auth.uid()
  LEFT JOIN LATERAL (
    SELECT COUNT(*) AS unread_count
    FROM public.chat_messages AS messages
    WHERE messages.channel_id = c.id
      AND messages.created_at > COALESCE(cm.joined_at, '1970-01-01'::timestamptz)
  ) AS unread ON TRUE
  WHERE EXISTS (
    SELECT 1
    FROM public.get_current_staff() AS active_staff
    WHERE active_staff.business_id = c.business_id
  )
    AND (cm.user_id = auth.uid() OR c.is_private IS FALSE);
END;
$guard$;

REVOKE ALL ON FUNCTION public.get_my_channels(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_channels(UUID) TO authenticated;

COMMENT ON FUNCTION public.get_my_channels(UUID) IS
  'Returns channels only for the authenticated user and their active business memberships.';
