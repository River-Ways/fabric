-- Security hardening for the client-callable platform activity emitter.
-- This migration constrains tenant attribution and recursively removes secret-shaped
-- keys from nested objects/arrays before telemetry is persisted.
CREATE OR REPLACE FUNCTION public.sanitize_platform_payload(p_payload jsonb)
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
  v_bad constant text[] := ARRAY[
    'password','token','secret','credential','api_key','apikey',
    'access_code','totp','session','authorization','cookie',
    'private_key','refresh_token','client_secret'
  ];
BEGIN
  IF p_payload IS NULL THEN
    RETURN '{}'::jsonb;
  END IF;

  CASE jsonb_typeof(p_payload)
    WHEN 'object' THEN
      v_out := '{}'::jsonb;
      FOR v_key, v_value IN SELECT key, value FROM jsonb_each(p_payload) LOOP
        IF NOT EXISTS (
          SELECT 1 FROM unnest(v_bad) AS bad(fragment)
          WHERE lower(v_key) LIKE '%' || bad.fragment || '%'
        ) THEN
          v_out := v_out || jsonb_build_object(v_key, public.sanitize_platform_payload(v_value));
        END IF;
      END LOOP;
      RETURN v_out;
    WHEN 'array' THEN
      FOR v_item IN SELECT value FROM jsonb_array_elements(p_payload) LOOP
        v_items := v_items || jsonb_build_array(public.sanitize_platform_payload(v_item));
      END LOOP;
      RETURN v_items;
    ELSE
      RETURN p_payload;
  END CASE;
END;
$function$;

CREATE OR REPLACE FUNCTION public.emit_platform_activity(
  p_event_type text,
  p_feature text DEFAULT NULL,
  p_business_id uuid DEFAULT NULL,
  p_result text DEFAULT NULL,
  p_severity text DEFAULT 'info',
  p_service text DEFAULT 'web-app',
  p_correlation_id text DEFAULT NULL,
  p_payload jsonb DEFAULT '{}'::jsonb
) RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $function$
DECLARE
  v_id bigint;
  v_actor uuid := auth.uid();
  v_email text;
  v_biz_name text;
  v_role text := auth.role();
  v_payload jsonb := COALESCE(p_payload, '{}'::jsonb);
BEGIN
  IF v_actor IS NULL AND v_role IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'Authentication required to emit platform activity'
      USING ERRCODE = '42501';
  END IF;

  IF p_event_type IS NULL OR length(trim(p_event_type)) = 0 OR length(p_event_type) > 120 THEN
    RAISE EXCEPTION 'Invalid platform activity event type' USING ERRCODE = '22023';
  END IF;
  IF p_feature IS NOT NULL AND length(p_feature) > 80 THEN
    RAISE EXCEPTION 'Platform activity feature is too long' USING ERRCODE = '22023';
  END IF;
  IF p_correlation_id IS NOT NULL AND length(p_correlation_id) > 128 THEN
    RAISE EXCEPTION 'Platform activity correlation ID is too long' USING ERRCODE = '22023';
  END IF;
  IF octet_length(v_payload::text) > 16384 THEN
    RAISE EXCEPTION 'Platform activity payload exceeds 16 KiB' USING ERRCODE = '22023';
  END IF;

  IF p_result IS NOT NULL AND p_result NOT IN ('started','completed','succeeded','failed','blocked','cancelled','skipped') THEN
    RAISE EXCEPTION 'Invalid platform activity result' USING ERRCODE = '22023';
  END IF;
  IF p_severity IS NULL OR p_severity NOT IN ('info','warn','error','critical') THEN
    p_severity := 'info';
  END IF;

  -- A browser-authenticated caller can report operational outcomes, but must
  -- not manufacture high-confidence security/operations severity. Trusted
  -- service-role emitters may retain the validated severity.
  IF v_role IS DISTINCT FROM 'service_role' THEN
    p_severity := 'info';
  END IF;

  IF v_actor IS NOT NULL AND p_business_id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1
      FROM public.staff s
      WHERE s.user_id = v_actor
        AND s.business_id = p_business_id
        AND COALESCE(s.is_active, TRUE) = TRUE
        AND COALESCE(s.active, TRUE) = TRUE
    ) THEN
      RAISE EXCEPTION 'Not authorized to attribute activity to this business'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  IF v_actor IS NOT NULL THEN
    SELECT u.email INTO v_email FROM auth.users u WHERE u.id = v_actor;
  END IF;
  SELECT b.name INTO v_biz_name FROM public.businesses b WHERE b.id = p_business_id;

  -- Authenticated browser clients may only identify their own web-app telemetry.
  -- Trusted service-role emitters retain their supplied service classification.
  IF v_actor IS NOT NULL THEN
    p_service := 'web-app';
  ELSIF p_service IS NULL OR p_service NOT IN ('web-app','edge-fn','db-trigger','cron') THEN
    p_service := 'edge-fn';
  END IF;

  INSERT INTO public.platform_activity_events
    (event_type, actor_id, actor_email, business_id, business_name, feature,
     result, severity, service, correlation_id, payload)
  VALUES
    (trim(p_event_type), v_actor, v_email, p_business_id, v_biz_name,
     p_feature, COALESCE(p_result,'completed'), p_severity, p_service,
     p_correlation_id, public.sanitize_platform_payload(v_payload))
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.sanitize_platform_payload(jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.sanitize_platform_payload(jsonb) TO authenticated, service_role;
REVOKE ALL ON FUNCTION public.emit_platform_activity(text,text,uuid,text,text,text,text,jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.emit_platform_activity(text,text,uuid,text,text,text,text,jsonb) TO authenticated, service_role;

COMMENT ON FUNCTION public.sanitize_platform_payload(jsonb) IS
  'Recursively removes credential-shaped keys from platform activity JSON objects and arrays.';
COMMENT ON FUNCTION public.emit_platform_activity(text,text,uuid,text,text,text,text,jsonb) IS
  'Platform telemetry writer. Authenticated actors may attribute events only to an active business membership; nested payloads are recursively sanitized and size-limited.';


-- Account classification labels do not grant permissions. Keep their audit
-- event distinct from actual security-role or permission changes.
CREATE OR REPLACE FUNCTION public.riverways_assign_account_type(
  p_user_id uuid,
  p_account_type text
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $function$
BEGIN
  IF NOT public.is_riverways_admin() THEN
    RETURN false;
  END IF;

  IF p_user_id IS NULL OR p_account_type IS NULL OR p_account_type NOT IN (
    'owner','admin','manager','staff','sales','marketing','finance','operations','viewer'
  ) THEN
    RETURN false;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM auth.users u WHERE u.id = p_user_id) THEN
    RETURN false;
  END IF;

  INSERT INTO public.riverways_account_types (user_id, account_type, assigned_by, updated_at)
  VALUES (p_user_id, p_account_type, auth.uid(), now())
  ON CONFLICT (user_id) DO UPDATE SET
    account_type = excluded.account_type,
    assigned_by = excluded.assigned_by,
    updated_at = excluded.updated_at;

  PERFORM public.emit_platform_activity(
    'platform.account_type_label_changed',
    'accounts',
    NULL,
    'completed',
    'info',
    'web-app',
    NULL,
    jsonb_build_object('target_user', p_user_id, 'account_type', p_account_type)
  );

  RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION public.riverways_assign_account_type(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_assign_account_type(uuid, text) TO authenticated;
