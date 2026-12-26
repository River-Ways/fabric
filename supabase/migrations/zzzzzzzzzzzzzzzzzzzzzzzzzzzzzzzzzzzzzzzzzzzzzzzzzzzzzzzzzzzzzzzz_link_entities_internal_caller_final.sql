-- Final tenant-safe relationship graph writer closure.
--
-- This migration must be later than every earlier link_entities guard. The
-- previous final closure trusted any claims payload without a subject because
-- it only tested claims->>'sub'. That accidentally treated JSON scalars,
-- empty objects, and role-only claims as trusted internal callers.
--
-- Contract:
--   absent/empty claims             -> trusted database-owned internal caller
--   object with role=service_role   -> trusted server caller
--   object with sub                 -> browser caller; require business member
--   malformed/non-object/unverifiable claims -> no write
--
-- PUBLIC/anon execution remains revoked. No-JWT access is reserved for
-- database-owned trigger/cron/direct-SQL paths, not anonymous API callers.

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
  v_claims_raw text;
  v_claims jsonb;
  v_subject text;
  v_role text;
BEGIN
  v_claims_raw := nullif(current_setting('request.jwt.claims', true), '');

  IF v_claims_raw IS NOT NULL THEN
    BEGIN
      v_claims := v_claims_raw::jsonb;
    EXCEPTION WHEN others THEN
      RETURN;
    END;

    IF jsonb_typeof(v_claims) IS DISTINCT FROM 'object' THEN
      RETURN;
    END IF;

    v_subject := v_claims ->> 'sub';
    v_role := v_claims ->> 'role';

    IF v_role IS DISTINCT FROM 'service_role' THEN
      IF v_subject IS NULL THEN
        RETURN;
      END IF;

      IF NOT EXISTS (
        SELECT 1
        FROM public.get_current_staff() cs
        WHERE cs.business_id = p_business_id
      ) THEN
        RETURN;
      END IF;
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
  IS 'Context graph writer: trusted server-side no-JWT/service-role callers may write; browser callers require business membership; unverifiable claims are refused.';

DO $assert$
DECLARE
  v_definition text;
  v_sig regprocedure := 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)'::regprocedure;
BEGIN
  SELECT pg_get_functiondef(v_sig) INTO v_definition;

  IF v_definition ILIKE '%assert_business_access%' THEN
    RAISE EXCEPTION 'link_entities final closure failed: unconditional assert_business_access remains';
  END IF;
  IF v_definition NOT ILIKE '%request.jwt.claims%'
     OR v_definition NOT ILIKE '%get_current_staff%'
     OR v_definition NOT ILIKE '%jsonb_typeof%'
     OR v_definition NOT ILIKE '%service_role%' THEN
    RAISE EXCEPTION 'link_entities final closure failed: claims-aware membership guard is incomplete';
  END IF;
  IF NOT has_function_privilege('authenticated', v_sig, 'EXECUTE') THEN
    RAISE EXCEPTION 'link_entities final closure failed: authenticated execution is missing';
  END IF;
  IF NOT has_function_privilege('service_role', v_sig, 'EXECUTE') THEN
    RAISE EXCEPTION 'link_entities final closure failed: service-role execution is missing';
  END IF;
  IF has_function_privilege('anon', v_sig, 'EXECUTE')
     OR has_function_privilege('public', v_sig, 'EXECUTE') THEN
    RAISE EXCEPTION 'link_entities final closure failed: anonymous/PUBLIC execution must remain revoked';
  END IF;
END;
$assert$;

COMMIT;
