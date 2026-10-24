-- Preserve pre-auth login-failure telemetry without allowing anonymous audit forgery.
-- The SPA currently emits only login_failed before authentication. Anonymous callers
-- cannot select a user ID, business, success result, or arbitrary event type.
CREATE OR REPLACE FUNCTION public.sanitize_security_audit_metadata(p_metadata jsonb)
RETURNS jsonb
LANGUAGE plpgsql
IMMUTABLE
SET search_path = pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_out jsonb;
  v_key text;
  v_value jsonb;
  v_item jsonb;
  v_items jsonb := '[]'::jsonb;
  v_blocked constant text[] := ARRAY[
    'password','token','secret','credential','api_key','apikey',
    'access_code','totp','session','authorization','cookie',
    'private_key','refresh_token','client_secret'
  ];
BEGIN
  IF p_metadata IS NULL THEN RETURN '{}'::jsonb; END IF;
  CASE jsonb_typeof(p_metadata)
    WHEN 'object' THEN
      v_out := '{}'::jsonb;
      FOR v_key, v_value IN SELECT key, value FROM jsonb_each(p_metadata) LOOP
        IF NOT EXISTS (
          SELECT 1 FROM unnest(v_blocked) AS b(fragment)
          WHERE lower(v_key) LIKE '%' || b.fragment || '%'
        ) THEN
          v_out := v_out || jsonb_build_object(v_key, public.sanitize_security_audit_metadata(v_value));
        END IF;
      END LOOP;
      RETURN v_out;
    WHEN 'array' THEN
      FOR v_item IN SELECT value FROM jsonb_array_elements(p_metadata) LOOP
        v_items := v_items || jsonb_build_array(public.sanitize_security_audit_metadata(v_item));
      END LOOP;
      RETURN v_items;
    ELSE
      RETURN p_metadata;
  END CASE;
END;
$function$;

CREATE OR REPLACE FUNCTION public.log_security_event(
  p_event_type text,
  p_user_id uuid DEFAULT NULL,
  p_email text DEFAULT NULL,
  p_ip_address text DEFAULT NULL,
  p_user_agent text DEFAULT NULL,
  p_business_id uuid DEFAULT NULL,
  p_metadata jsonb DEFAULT '{}'::jsonb,
  p_success boolean DEFAULT true
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_role text := COALESCE(
    NULLIF(current_setting('request.jwt.claim.role', true), ''),
    auth.role()
  );
  v_email text;
  v_event_type text := lower(trim(COALESCE(p_event_type, '')));
  v_metadata jsonb := COALESCE(p_metadata, '{}'::jsonb);
BEGIN
  IF octet_length(v_metadata::text) > 8192 THEN
    RAISE EXCEPTION 'Security audit metadata exceeds 8 KiB' USING ERRCODE = '22023';
  END IF;

  IF v_role = 'anon' OR (v_actor IS NULL AND v_role IS DISTINCT FROM 'service_role') THEN
    -- The only supported anonymous use is recording a failed login attempt.
    IF v_role IS DISTINCT FROM 'anon'
       OR v_event_type <> 'login_failed'
       OR p_success IS DISTINCT FROM FALSE
       OR p_user_id IS NOT NULL
       OR p_business_id IS NOT NULL THEN
      RAISE EXCEPTION 'Anonymous security audit event not permitted' USING ERRCODE = '42501';
    END IF;
    v_email := NULLIF(lower(trim(COALESCE(p_email, ''))), '');
    IF v_email IS NULL OR length(v_email) > 320 THEN
      RAISE EXCEPTION 'A valid email identifier is required for login-failure telemetry' USING ERRCODE = '22023';
    END IF;
  ELSE
    IF v_role IS DISTINCT FROM 'service_role' AND p_user_id IS NOT NULL AND p_user_id IS DISTINCT FROM v_actor THEN
      RAISE EXCEPTION 'Cannot log a security event for another user' USING ERRCODE = '42501';
    END IF;
    IF v_role IS DISTINCT FROM 'service_role' AND p_business_id IS NOT NULL AND NOT EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.user_id = v_actor
        AND s.business_id = p_business_id
        AND COALESCE(s.is_active, TRUE)
        AND COALESCE(s.active, TRUE)
    ) THEN
      RAISE EXCEPTION 'Business access denied' USING ERRCODE = '42501';
    END IF;
    SELECT u.email INTO v_email FROM auth.users u WHERE u.id = v_actor;
  END IF;
  IF v_role = 'service_role' THEN
    v_email := NULLIF(lower(trim(COALESCE(p_email, ''))), '');
  END IF;

  INSERT INTO public.security_audit_log
    (event_type, user_id, email, ip_address, user_agent, business_id, metadata, success)
  VALUES
    (v_event_type, CASE WHEN v_role = 'service_role' THEN p_user_id ELSE v_actor END, v_email,
     CASE WHEN v_role = 'service_role' THEN left(p_ip_address, 128) ELSE NULL END,
     CASE WHEN v_role = 'service_role' THEN left(p_user_agent, 1024) ELSE NULL END,
     p_business_id, public.sanitize_security_audit_metadata(v_metadata),
     CASE WHEN v_role = 'anon' THEN FALSE ELSE COALESCE(p_success, TRUE) END);
END;
$function$;

REVOKE ALL ON FUNCTION public.sanitize_security_audit_metadata(jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.sanitize_security_audit_metadata(jsonb) TO authenticated, service_role;
REVOKE ALL ON FUNCTION public.log_security_event(text, uuid, text, text, text, uuid, jsonb, boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.log_security_event(text, uuid, text, text, text, uuid, jsonb, boolean) TO anon, authenticated, service_role;

COMMENT ON FUNCTION public.log_security_event(text, uuid, text, text, text, uuid, jsonb, boolean) IS
  'Security audit writer. Anonymous callers may only record failed-login telemetry with no caller-selected user/business identity; authenticated callers are bound to auth.uid(); metadata is recursively sanitized.';
