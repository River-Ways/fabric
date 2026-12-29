-- Close the role-only JWT gap in link_entities tenant authorization.
--
-- The prior guard identified a browser session only when the JWT had a sub
-- claim. Anonymous Supabase JWTs carry role='anon' without sub, so they were
-- mistaken for internal no-JWT callers. Keep internal no-JWT and service-role
-- execution working, but treat every other non-empty claims object as a
-- browser context and require business membership.
--
-- link_entities has no direct authenticated-client caller. Its application
-- caller is the SECURITY DEFINER event handler; scheduled/edge internal work
-- uses service_role. Remove direct API execution from authenticated and anon
-- so a client cannot bypass the trusted event path by manipulating request
-- claim settings. The event handler's owner context and service_role retain
-- the intended internal path.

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
  v_is_service_role boolean;
BEGIN
  v_claims := coalesce(
    nullif(current_setting('request.jwt.claims', true), ''),
    '{}'
  )::jsonb;

  IF jsonb_typeof(v_claims) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Invalid JWT claims context for relationship graph write'
      USING ERRCODE = '42501';
  END IF;

  v_is_service_role := coalesce(v_claims->>'role' = 'service_role', false);

  -- An empty claims object is a server-side internal session. A service-role
  -- JWT is also an explicitly trusted internal caller. Every other non-empty
  -- claims object, including role-only anon JWTs, is a browser context.
  IF v_claims <> '{}'::jsonb AND NOT v_is_service_role THEN
    IF NOT EXISTS (
      SELECT 1
      FROM public.get_current_staff() cs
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
    metadata = excluded.metadata,
    confidence = coalesce(excluded.confidence, entity_relationships.confidence);
END;
$fn$;

COMMENT ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb) IS
  'Create or update a relationship edge. Internal no-JWT and service_role callers are trusted; every other JWT context, including role-only anon, must be a member of the target business. Direct API execution is restricted to service_role; application event handlers call through their SECURITY DEFINER owner context.';

REVOKE ALL ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  TO service_role;

DO $verify$
DECLARE
  v_signature regprocedure :=
    'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)'::regprocedure;
BEGIN
  IF has_function_privilege('anon', v_signature, 'EXECUTE') THEN
    RAISE EXCEPTION 'link_entities must not be executable by anon';
  END IF;
  IF has_function_privilege('authenticated', v_signature, 'EXECUTE') THEN
    RAISE EXCEPTION 'link_entities must not be directly executable by authenticated';
  END IF;
  IF NOT has_function_privilege('service_role', v_signature, 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role must retain link_entities execution';
  END IF;
  IF position('jsonb_typeof(v_claims) IS DISTINCT FROM ''object''' in pg_get_functiondef(v_signature)) = 0
     OR position('v_claims <> ''{}''::jsonb' in pg_get_functiondef(v_signature)) = 0
     OR position('coalesce(v_claims->>''role'' = ''service_role'', false)' in pg_get_functiondef(v_signature)) = 0 THEN
    RAISE EXCEPTION 'link_entities role-aware JWT guard is missing';
  END IF;
END;
$verify$;
