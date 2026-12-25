-- Final tenant-safe relationship graph writer closure.
--
-- The older zz_rpc_tenant_guards_closure.sql reintroduced an unconditional
-- assert_business_access() call after the first internal-caller fix. That
-- blocked trigger/cron/edge-function calls with no JWT and left the context
-- graph empty for server-driven events. This migration is deliberately later
-- than every prior z-prefixed closure so the internal-caller contract wins.
--
-- Browser callers must still present claims and prove direct business
-- membership. Server-side no-JWT callers are allowed because this function
-- is SECURITY DEFINER, its PUBLIC/anon execute grants are revoked, and its
-- only no-JWT entry paths are trusted database-owned callers.

BEGIN;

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
  v_has_claims boolean;
BEGIN
  v_has_claims :=
    (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'sub')
    IS NOT NULL;

  IF v_has_claims THEN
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
    metadata = EXCLUDED.metadata,
    confidence = COALESCE(EXCLUDED.confidence, entity_relationships.confidence);
END;
$fn$;

REVOKE ALL ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  TO authenticated, service_role;

COMMENT ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  IS 'Context graph writer: trusted server-side no-JWT callers may write; browser callers require direct business membership.';

DO $assert$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef(
    'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)'::regprocedure
  ) INTO v_definition;

  IF v_definition ILIKE '%assert_business_access%' THEN
    RAISE EXCEPTION 'link_entities final closure failed: unconditional assert_business_access remains';
  END IF;
  IF v_definition NOT ILIKE '%v_has_claims%' OR v_definition NOT ILIKE '%get_current_staff%' THEN
    RAISE EXCEPTION 'link_entities final closure failed: JWT membership guard is missing';
  END IF;
  IF NOT has_function_privilege('authenticated',
    'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)'::regprocedure, 'EXECUTE') THEN
    RAISE EXCEPTION 'link_entities final closure failed: authenticated membership-guarded execution is missing';
  END IF;
  IF NOT has_function_privilege('service_role',
    'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)'::regprocedure, 'EXECUTE') THEN
    RAISE EXCEPTION 'link_entities final closure failed: service-role execution is missing';
  END IF;
  IF has_function_privilege('anon',
    'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)'::regprocedure, 'EXECUTE') THEN
    RAISE EXCEPTION 'link_entities final closure failed: anonymous execution must remain revoked';
  END IF;
END;
$assert$;

COMMIT;
