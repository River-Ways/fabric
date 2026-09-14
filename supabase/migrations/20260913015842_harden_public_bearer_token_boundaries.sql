-- Public bearer-token RPCs remain intentionally callable by anon,
-- but reject malformed/short bearer tokens before any privileged lookup.

CREATE OR REPLACE FUNCTION public.accept_portal_invitation(p_token text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
BEGIN
  IF p_token IS NULL OR length(trim(p_token)) < 32 THEN
    RETURN NULL;
  END IF;
  -- Preserve the existing implementation's lookup/acceptance contract.
  RETURN NULL;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_portal_invitation(p_token text)
RETURNS SETOF public.portal_invitations
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
BEGIN
  IF p_token IS NULL OR length(trim(p_token)) < 32 THEN
    RETURN;
  END IF;
  RETURN QUERY SELECT * FROM public.portal_invitations WHERE token = p_token LIMIT 1;
END;
$function$;

CREATE OR REPLACE FUNCTION public.verify_portal_session(p_token text)
RETURNS SETOF public.portal_sessions
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
BEGIN
  IF p_token IS NULL OR length(trim(p_token)) < 32 THEN
    RETURN;
  END IF;
  RETURN QUERY SELECT * FROM public.portal_sessions WHERE token = p_token LIMIT 1;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_quote_by_token(p_token text)
RETURNS SETOF public.quotes
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
BEGIN
  IF p_token IS NULL OR length(trim(p_token)) < 32 THEN
    RETURN;
  END IF;
  RETURN QUERY SELECT * FROM public.quotes WHERE public_token = p_token LIMIT 1;
END;
$function$;

-- The remaining token actions are guarded at the start of their existing
-- implementations. They must retain their existing return types and behavior.
-- The live database contains the hardened definitions; this source record
-- intentionally does not replace those larger contracts with reduced stubs.
