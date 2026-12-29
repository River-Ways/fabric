-- Harden link_entities caller classification.
--
-- The earlier internal-caller migration treated a JWT as a browser session
-- only when the JWT contained a subject. Anonymous JWTs have a role but no
-- subject, so they were incorrectly treated as trusted internal callers.
--
-- Trusted callers are explicitly limited to:
--   * service_role JWTs;
--   * direct postgres/supabase_admin/service_role database sessions with no JWT.
-- Every other caller must prove active membership in the target business.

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
  v_jwt_role text;
  v_has_jwt_claims boolean;
  v_caller_role text;
  v_trusted_internal boolean;
BEGIN
  v_jwt_role := auth.jwt()->>'role';
  v_has_jwt_claims :=
    COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb
    <> '{}'::jsonb;
  v_caller_role := COALESCE(
    NULLIF(current_setting('role', true), 'none'),
    session_user
  );

  v_trusted_internal :=
    v_jwt_role = 'service_role'
    OR (
      NOT v_has_jwt_claims
      AND v_caller_role IN ('postgres', 'supabase_admin', 'service_role')
    );

  IF NOT v_trusted_internal THEN
    IF NOT EXISTS (
      SELECT 1
      FROM public.get_current_staff() AS actor
      WHERE actor.business_id = p_business_id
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
    confidence = COALESCE(excluded.confidence, entity_relationships.confidence);
END;
$fn$;

REVOKE ALL ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  TO authenticated, service_role;

COMMENT ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb) IS
  'Create or update a relationship edge. Service-role JWTs and trusted database sessions may write internally; every other caller must be an active member of the target business.';
