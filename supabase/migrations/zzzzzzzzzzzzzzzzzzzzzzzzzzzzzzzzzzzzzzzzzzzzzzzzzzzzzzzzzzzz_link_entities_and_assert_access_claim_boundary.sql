-- Final role-aware closure for internal tenant RPC bypasses.
--
-- The prior internal-caller closure trusted session_user = postgres whenever
-- auth.uid() was NULL. In SQL integration tests (and any privileged DB session
-- carrying simulated browser claims), an anon JWT with role=anon and no sub
-- therefore looked like a no-JWT internal caller. This migration checks the
-- JWT claim object before allowing the privileged-session fallback.
--
-- A true no-JWT postgres/supabase_admin session and an explicit service_role
-- JWT remain trusted. Every non-empty non-service JWT must prove membership.

BEGIN;

-- Membership predicates must use the same role-aware distinction. The older
-- "sub IS NULL means internal" rule also trusted role-only anon JWTs.
CREATE OR REPLACE FUNCTION public.is_business_member(p_business_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path = public, auth, pg_temp
AS $function$
  WITH request_context AS (
    SELECT COALESCE(
      NULLIF(current_setting('request.jwt.claims', true), ''),
      '{}'
    )::jsonb AS claims
  )
  SELECT CASE
    WHEN (
      (claims = '{}'::jsonb AND session_user IN ('postgres', 'supabase_admin', 'service_role'))
      OR claims->>'role' = 'service_role'
      OR auth.role() = 'service_role'
    ) THEN true
    ELSE EXISTS (
      SELECT 1
        FROM public.get_current_accessible_businesses() AS ab
       WHERE ab.business_id = p_business_id
    )
  END
  FROM request_context;
$function$;

CREATE OR REPLACE FUNCTION public.has_business_role(
  p_business_id uuid,
  p_roles text[]
)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path = public, auth, pg_temp
AS $function$
  WITH request_context AS (
    SELECT COALESCE(
      NULLIF(current_setting('request.jwt.claims', true), ''),
      '{}'
    )::jsonb AS claims
  )
  SELECT CASE
    WHEN (
      (claims = '{}'::jsonb AND session_user IN ('postgres', 'supabase_admin', 'service_role'))
      OR claims->>'role' = 'service_role'
      OR auth.role() = 'service_role'
    ) THEN true
    ELSE EXISTS (
      SELECT 1
        FROM public.get_current_staff() AS cs
       WHERE cs.business_id = p_business_id
         AND cs.role = ANY(p_roles)
    )
  END
  FROM request_context;
$function$;

-- Membership helpers are callable by authenticated application sessions and
-- trusted service-role jobs, but not by anonymous browser sessions.
REVOKE ALL ON FUNCTION public.is_business_member(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_business_member(uuid) TO authenticated, service_role;
REVOKE ALL ON FUNCTION public.has_business_role(uuid, text[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_business_role(uuid, text[]) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.assert_business_access(p_business_id uuid)
RETURNS void
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  v_claims jsonb;
  v_service_role boolean;
BEGIN
  IF p_business_id IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;

  v_claims := COALESCE(
    NULLIF(current_setting('request.jwt.claims', true), ''),
    '{}'
  )::jsonb;

  v_service_role :=
    v_claims->>'role' = 'service_role'
    OR auth.role() = 'service_role';

  -- Only an actually empty claim set may use the privileged database-session
  -- fallback. A role-only anon JWT is non-empty and must not bypass membership.
  IF v_service_role
     OR (
       v_claims = '{}'::jsonb
       AND session_user IN ('postgres', 'supabase_admin', 'service_role')
     ) THEN
    RETURN;
  END IF;

  IF NOT public.is_business_member(p_business_id) THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.assert_business_access(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.assert_business_access(uuid) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.link_entities(
  p_business_id uuid,
  p_source_type text,
  p_source_id uuid,
  p_relationship text,
  p_target_type text,
  p_target_id uuid,
  p_origin text DEFAULT 'derived',
  p_confidence numeric DEFAULT NULL,
  p_metadata jsonb DEFAULT '{}'::jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  v_claims jsonb;
  v_is_internal_service_role boolean;
BEGIN
  v_claims := COALESCE(
    NULLIF(current_setting('request.jwt.claims', true), ''),
    '{}'
  )::jsonb;

  -- SECURITY DEFINER changes current_user to the function owner. Never
  -- use current_user here to identify the caller: the owner may be service_role,
  -- which would silently trust every anonymous caller.
  v_is_internal_service_role := v_claims->>'role' = 'service_role';

  -- Any non-empty non-service JWT is a browser/user context, including anon
  -- tokens which have a role but no sub. Do not confuse those with no-JWT
  -- internal calls from triggers, cron, webhooks or server-side jobs.
  IF v_claims <> '{}'::jsonb AND NOT v_is_internal_service_role THEN
    IF NOT EXISTS (
      SELECT 1
        FROM public.get_current_staff() AS cs
       WHERE cs.business_id = p_business_id
    ) THEN
      RETURN;
    END IF;
  END IF;

  INSERT INTO public.entity_relationships (
    business_id, source_type, source_id,
    relationship, target_type, target_id,
    origin, confidence, metadata
  )
  VALUES (
    p_business_id, p_source_type, p_source_id,
    p_relationship, p_target_type, p_target_id,
    p_origin, p_confidence, p_metadata
  )
  ON CONFLICT (business_id, source_type, source_id, relationship, target_type, target_id)
  DO UPDATE SET
    metadata = EXCLUDED.metadata,
    confidence = COALESCE(EXCLUDED.confidence, entity_relationships.confidence);
END;
$fn$;

COMMENT ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb) IS
  'Create or update a relationship edge. Internal no-JWT and service_role callers are trusted; every non-empty non-service JWT, including anon tokens without sub, must prove target-business membership.';

REVOKE ALL ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  TO authenticated, service_role;

DO $verify$
DECLARE
  v_assert text;
  v_link text;
BEGIN
  SELECT pg_get_functiondef('public.assert_business_access(uuid)'::regprocedure)
    INTO v_assert;
  SELECT pg_get_functiondef('public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)'::regprocedure)
    INTO v_link;

  IF pg_get_functiondef('public.is_business_member(uuid)'::regprocedure)
       NOT LIKE '%claims = ''{}''::jsonb%' THEN
    RAISE EXCEPTION 'is_business_member is missing role-aware JWT discrimination';
  END IF;
  IF pg_get_functiondef('public.has_business_role(uuid,text[])'::regprocedure)
       NOT LIKE '%claims = ''{}''::jsonb%' THEN
    RAISE EXCEPTION 'has_business_role is missing role-aware JWT discrimination';
  END IF;
  IF has_function_privilege('anon', 'public.is_business_member(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.has_business_role(uuid,text[])', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.is_business_member(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.has_business_role(uuid,text[])', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.is_business_member(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.has_business_role(uuid,text[])', 'EXECUTE') THEN
    RAISE EXCEPTION 'membership helper EXECUTE privileges are not correctly scoped';
  END IF;
  IF position('v_claims = ''{}''::jsonb' IN v_assert) = 0
     OR position('session_user IN' IN v_assert) = 0
     OR position('v_claims->>''role'' = ''service_role''' IN v_assert) = 0 THEN
    RAISE EXCEPTION 'assert_business_access is missing role-aware internal caller discrimination';
  END IF;
  IF position('v_claims <> ''{}''::jsonb' IN v_link) = 0
     OR position('v_claims->>''role'' = ''service_role''' IN v_link) = 0 THEN
    RAISE EXCEPTION 'link_entities is missing role-aware JWT discrimination';
  END IF;
  IF position('current_user = ''service_role''' IN v_link) > 0 THEN
    RAISE EXCEPTION 'link_entities must not trust current_user inside SECURITY DEFINER';
  END IF;
  IF has_function_privilege('anon', 'public.assert_business_access(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anonymous role unexpectedly has EXECUTE on internal authorization functions';
  END IF;
END;
$verify$;

COMMIT;
