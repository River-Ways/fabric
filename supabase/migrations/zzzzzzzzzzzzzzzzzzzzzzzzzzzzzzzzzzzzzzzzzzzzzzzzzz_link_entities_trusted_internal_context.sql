-- Final tenant graph writer authorization closure.
--
-- The earlier link_entities internal-caller fix was ordered before the broad
-- tenant RPC guard injection. That later migration injected assert_business_access
-- into this function and reintroduced the no-JWT failure. Re-apply the specific
-- dual-context contract after all broad guard injections:
--   * trusted server-side no-JWT sessions may write derived graph edges;
--   * browser sessions must prove membership of the target business;
--   * anon/PUBLIC cannot reach the SECURITY DEFINER writer.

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
  IF p_business_id IS NULL THEN
    RAISE EXCEPTION 'business context required' USING ERRCODE = '42501';
  END IF;

  v_has_claims :=
    (COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb ->> 'sub')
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
  'Create or update a relationship edge. Trusted server-side no-JWT callers are allowed; JWT browser callers must be active members of the target business.';
