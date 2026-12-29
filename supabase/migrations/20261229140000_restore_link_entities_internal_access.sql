-- Restore the explicit caller-class authorization contract for link_entities.
--
-- The generic tenant-RPC closure later injected assert_business_access() into
-- this SECURITY DEFINER function. That generic guard is not suitable here:
-- link_entities already distinguishes internal server calls (no JWT subject)
-- from browser calls (JWT subject + business membership). The injected guard
-- incorrectly rejected the internal event-bus path and broke cross-module
-- relationship creation.
--
-- Keep the explicit guard here. Execution remains unavailable to PUBLIC/anon;
-- authenticated callers must prove membership, while service_role/internal
-- callers can execute without a browser JWT.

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
AS $function$
DECLARE
  v_has_claims boolean;
BEGIN
  IF p_business_id IS NULL
     OR p_source_id IS NULL
     OR p_target_id IS NULL
     OR p_source_type IS NULL
     OR p_target_type IS NULL
     OR p_relationship IS NULL THEN
    RAISE EXCEPTION 'Invalid relationship edge' USING ERRCODE = '22023';
  END IF;

  v_has_claims :=
    (COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'sub')
    IS NOT NULL;

  IF v_has_claims AND NOT EXISTS (
    SELECT 1
    FROM public.get_current_staff() cs
    WHERE cs.business_id = p_business_id
  ) THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.entity_relationships (
    business_id, source_type, source_id,
    relationship, target_type, target_id,
    origin, confidence, metadata
  )
  VALUES (
    p_business_id, p_source_type, p_source_id,
    p_relationship, p_target_type, p_target_id,
    p_origin, p_confidence, COALESCE(p_metadata, '{}'::jsonb)
  )
  ON CONFLICT (business_id, source_type, source_id, relationship, target_type, target_id)
  DO UPDATE SET
    metadata = EXCLUDED.metadata,
    confidence = COALESCE(EXCLUDED.confidence, entity_relationships.confidence);
END;
$function$;

COMMENT ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb) IS
  'Create or update a relationship edge. Internal service/event-bus callers without a JWT subject are allowed; browser callers require membership of the target business.';

REVOKE ALL ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  TO authenticated, service_role;
