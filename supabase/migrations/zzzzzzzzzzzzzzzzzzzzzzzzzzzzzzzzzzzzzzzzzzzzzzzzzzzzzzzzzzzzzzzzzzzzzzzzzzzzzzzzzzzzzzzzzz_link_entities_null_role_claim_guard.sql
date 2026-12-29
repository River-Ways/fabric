-- Close SQL-NULL authorization bypass in the final relationship-graph writer.
--
-- ROOT CAUSE:
-- The preceding final-order link_entities migration assigned:
--   v_is_internal_service_role := v_claims->>'role' = 'service_role';
-- For a normal authenticated JWT containing {sub: ...} but no role claim,
-- that expression evaluates to NULL. Consequently:
--   v_claims <> '{}' AND NOT v_is_internal_service_role
-- also evaluates to NULL, and a PL/pgSQL IF treats NULL as false. The
-- membership guard was skipped and the SECURITY DEFINER writer proceeded.
--
-- This migration is deliberately later than the prior 80-z helper hardening
-- migration and all earlier link_entities definitions. It preserves:
--   * empty-claims internal trigger/cron callers;
--   * explicit service_role JWT callers;
--   * business membership checks for every other non-empty JWT;
--   * the existing PUBLIC/anon execution lockdown.
--
-- Append-only: do not rewrite an earlier migration that may already be applied.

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
  v_claims jsonb;
  v_is_internal_service_role boolean;
BEGIN
  v_claims := COALESCE(
    NULLIF(current_setting('request.jwt.claims', true), ''),
    '{}'
  )::jsonb;

  -- A missing role claim is NOT evidence of a service-role caller.
  -- COALESCE is essential: SQL NULL must never skip the membership branch.
  v_is_internal_service_role :=
    COALESCE(v_claims->>'role' = 'service_role', false);

  -- Every non-empty non-service JWT is a browser/user context, including
  -- authenticated JWTs with only a subject and anonymous JWTs with no subject.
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
  'Relationship graph writer. Empty-claims internal callers and explicit service_role JWTs are trusted. Every other non-empty JWT must resolve to active staff membership in the target business; a missing JWT role is never treated as service_role.';

REVOKE ALL ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  TO authenticated, service_role;

DO $verify$
DECLARE
  v_source text;
BEGIN
  SELECT pg_get_functiondef(
    'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)'::regprocedure
  ) INTO v_source;

  IF position('COALESCE(v_claims->>''role'' = ''service_role'', false)' IN v_source) = 0 THEN
    RAISE EXCEPTION 'link_entities service-role discriminator must coalesce missing role claims to false';
  END IF;
  IF position('v_claims <> ''{}''::jsonb' IN v_source) = 0
     OR position('NOT v_is_internal_service_role' IN v_source) = 0
     OR position('get_current_staff()' IN v_source) = 0 THEN
    RAISE EXCEPTION 'link_entities is missing the non-empty JWT membership guard';
  END IF;
  IF has_function_privilege('anon', 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)', 'EXECUTE')
     OR has_function_privilege('PUBLIC', 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon/PUBLIC must not execute link_entities';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated/service_role execute grants are missing';
  END IF;
END;
$verify$;

COMMIT;
