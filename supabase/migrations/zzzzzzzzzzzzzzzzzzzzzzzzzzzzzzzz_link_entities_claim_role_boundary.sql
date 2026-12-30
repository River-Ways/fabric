-- Close the no-sub claim bypass in the relationship graph writer.
--
-- A browser JWT can carry {"role":"anon"} without a "sub". The previous
-- internal-caller discriminator checked only "sub", so an anonymous browser
-- request was mistaken for a server-side no-JWT call and could reach the
-- SECURITY DEFINER graph writer. Treat every non-empty JWT claim set as a
-- browser/user context unless it explicitly carries the trusted service_role.
--
-- The writer remains unavailable to anon via EXECUTE grants, and authenticated
-- callers still require membership in the target business. Internal cron,
-- trigger, webhook and service-role callers retain their intended path.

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

  v_is_internal_service_role :=
    current_user = 'service_role'
    OR v_claims->>'role' = 'service_role';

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

COMMIT;
