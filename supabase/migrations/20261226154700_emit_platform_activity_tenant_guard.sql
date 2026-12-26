-- ============================================================================
-- Security closure: tenant-authorized platform activity emission.
-- Replaces the original SECURITY DEFINER writer, which accepted an arbitrary
-- business_id from authenticated callers without proving membership.
--
-- Authenticated callers may emit global events (NULL business_id) or events
-- for a business in their active accessible-business set. Service-role callers
-- remain trusted for Edge Function/system events. Anonymous/no-JWT callers are
-- denied. Actor identity is always derived from auth.uid().
-- ============================================================================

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
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_id bigint;
  v_actor uuid := auth.uid();
  v_jwt_role text := coalesce(\n    nullif(current_setting('request.jwt.claim.role', true), ''),\n    nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role'\n  );
  v_email text;
  v_biz_name text;
BEGIN
  -- Do not treat a missing subject as a trusted server context: a caller with
  -- no authenticated identity must present the explicit service_role claim.
  IF v_actor IS NULL AND v_jwt_role IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED: authenticated identity required'
      USING ERRCODE = '42501';
  END IF;

  -- A service-role Edge Function may emit for any tenant. A user session may
  -- emit only for a business in its own active accessible-business set.
  IF v_actor IS NOT NULL
     AND p_business_id IS NOT NULL
     AND NOT public.is_business_member(p_business_id) THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED: business membership required'
      USING ERRCODE = '42501';
  END IF;

  IF p_event_type IS NULL OR p_event_type = '' THEN
    RETURN NULL;
  END IF;

  IF p_severity NOT IN ('info','warn','error','critical') THEN
    p_severity := 'info';
  END IF;

  IF v_actor IS NOT NULL THEN
    SELECT email INTO v_email FROM auth.users WHERE id = v_actor;
  END IF;

  IF p_business_id IS NOT NULL THEN
    SELECT name INTO v_biz_name FROM public.businesses WHERE id = p_business_id;
  END IF;

  INSERT INTO public.platform_activity_events
    (event_type, actor_id, actor_email, business_id, business_name, feature,
     result, severity, service, correlation_id, payload)
  VALUES
    (p_event_type, v_actor, v_email, p_business_id, v_biz_name, p_feature,
     coalesce(p_result,'completed'), p_severity, p_service, p_correlation_id,
     public.sanitize_platform_payload(p_payload))
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.emit_platform_activity(text,text,uuid,text,text,text,text,jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.emit_platform_activity(text,text,uuid,text,text,text,text,jsonb)
  TO authenticated, service_role;

COMMENT ON FUNCTION public.emit_platform_activity(text,text,uuid,text,text,text,text,jsonb) IS
  'Tenant-authorized activity emitter. Authenticated callers require active business membership; service_role is trusted for server events. Actor identity is derived from auth.uid(); payload is sanitized.';
