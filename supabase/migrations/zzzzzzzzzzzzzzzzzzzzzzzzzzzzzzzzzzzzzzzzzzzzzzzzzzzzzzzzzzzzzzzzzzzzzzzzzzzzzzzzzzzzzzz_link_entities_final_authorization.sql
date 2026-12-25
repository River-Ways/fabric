-- Final authorization override for link_entities.
--
-- The tenant RPC closure injects assert_business_access(p_business_id) into
-- every authenticated-callable SECURITY DEFINER RPC with that argument.
-- That generic guard breaks internal event-bus callers, which intentionally
-- have no end-user JWT. This migration sorts after the tenant closure and
-- restores the same split used by the internal meeting-decision writer:
--   * authenticated JWT callers must be active members of the business;
--   * service_role and trusted database/cron/trigger callers may proceed;
--   * PUBLIC and anon cannot invoke this writer.
--
-- Keep this as the final definition. A later generic tenant-guard migration
-- must either exclude link_entities or preserve this dual-context contract.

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
SET search_path = public, auth, extensions, pg_temp
AS $fn$
DECLARE
  v_has_claims boolean;
BEGIN
  -- Internal event-bus callers (triggers, cron and service-side dispatch)
  -- have no JWT subject. The function's PUBLIC/anon grants are revoked below,
  -- so a no-JWT browser caller cannot reach this writer. When JWT claims exist,
  -- require the caller to be an active member of the target business.
  v_has_claims :=
    (COALESCE(
      NULLIF(current_setting('request.jwt.claims', true), ''),
      '{}'
    )::jsonb->>'sub') IS NOT NULL;

  IF v_has_claims THEN
    PERFORM public.assert_business_access(p_business_id);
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

COMMENT ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb) IS
  'Idempotent context-graph writer. Authenticated JWT callers must pass assert_business_access; service-role and trusted database callers support internal event propagation.';

DO $verify$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef(
    'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)'::regprocedure
  ) INTO v_definition;

  IF position('assert_business_access' IN v_definition) = 0
     OR position('request.jwt.claims' IN v_definition) = 0
     OR position('entity_relationships' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'link_entities final authorization definition is incomplete';
  END IF;

  IF has_function_privilege('anon',
       'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)',
       'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute link_entities';
  END IF;
END
$verify$;
