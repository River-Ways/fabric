-- Public invitation preview exposes only non-personal details protected by
-- the high-entropy invitation bearer token. The invitee's email is never
-- returned to an anonymous caller; acceptance still verifies auth.uid() email
-- inside the authenticated accept_invite RPC.
BEGIN;

CREATE OR REPLACE FUNCTION public.get_invite_public_info(invite_token text)
RETURNS TABLE(
  business_id uuid,
  business_name text,
  role text,
  invited_by_name text,
  valid boolean,
  expires_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, extensions, auth, storage, pg_temp
AS $function$
BEGIN
  IF invite_token IS NULL OR length(btrim(invite_token)) < 32 THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    i.business_id,
    b.name,
    i.role,
    COALESCE(s.name, 'Admin'),
    (NOT i.used AND (i.expires_at IS NULL OR i.expires_at > now())),
    i.expires_at
  FROM public.invites AS i
  JOIN public.businesses AS b ON b.id = i.business_id
  LEFT JOIN public.staff AS s ON s.id = i.created_by
  WHERE i.token = btrim(invite_token)
    AND i.used = false
    AND (i.expires_at IS NULL OR i.expires_at > now());
END;
$function$;

REVOKE ALL ON FUNCTION public.get_invite_public_info(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_invite_public_info(text) TO anon, authenticated;

COMMENT ON FUNCTION public.get_invite_public_info(text) IS
  'Returns non-personal invitation preview details for a high-entropy invite token. Never returns the invitee email; accept_invite enforces authenticated email matching.';

COMMIT;
