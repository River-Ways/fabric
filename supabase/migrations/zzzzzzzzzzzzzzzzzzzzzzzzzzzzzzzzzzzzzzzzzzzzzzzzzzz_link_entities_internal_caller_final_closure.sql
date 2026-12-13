-- zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_link_entities_internal_caller_final_closure.sql
--
-- FINAL ORDERING CLOSURE: restore the internal-caller contract for
-- public.link_entities after zzzzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql.
--
-- ROOT CAUSE
-- The tenant RPC closure dynamically injects assert_business_access(p_business_id)
-- into every authenticated-callable SECURITY DEFINER PL/pgSQL function with a
-- p_business_id argument. That blanket pass also rewrites link_entities, even
-- though the earlier link_entities_internal_callers migration deliberately
-- gives it a different, safe contract: internal no-JWT callers are allowed;
-- browser callers must prove membership.
--
-- The cross-module journey matrix caught the regression on a clean replay:
-- the internal no-JWT call reached assert_business_access and raised
-- NOT_AUTHORIZED. This additive migration is deliberately ordered after every
-- current z-prefixed migration so the final function body is deterministic.
--
-- SECURITY CONTRACT
-- - PUBLIC and anon cannot execute this SECURITY DEFINER writer.
-- - authenticated callers carry JWT claims and must be members of p_business_id.
-- - service_role and trusted database/trigger callers may call without JWT claims.
-- - a browser caller for another tenant produces no relationship row.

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
    confidence = coalesce(EXCLUDED.confidence, entity_relationships.confidence);
END;
$fn$;

COMMENT ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb) IS
  'Internal no-JWT callers may write graph edges; browser callers must be members of the target business. PUBLIC and anon execution are revoked.';

REVOKE ALL ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  TO authenticated, service_role;

DO $assert$
DECLARE
  v_body text;
BEGIN
  SELECT p.prosrc INTO v_body
  FROM pg_proc p
  WHERE p.oid = 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)'::regprocedure;

  IF v_body ILIKE '%assert_business_access%' THEN
    RAISE EXCEPTION 'link_entities final closure failed: blanket tenant guard was reintroduced';
  END IF;
  IF v_body NOT ILIKE '%get_current_staff%' THEN
    RAISE EXCEPTION 'link_entities final closure failed: browser membership guard is missing';
  END IF;
  IF has_function_privilege('anon', 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'link_entities final closure failed: anon still has EXECUTE';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'link_entities final closure failed: authenticated writer grant is missing';
  END IF;
END;
$assert$;
