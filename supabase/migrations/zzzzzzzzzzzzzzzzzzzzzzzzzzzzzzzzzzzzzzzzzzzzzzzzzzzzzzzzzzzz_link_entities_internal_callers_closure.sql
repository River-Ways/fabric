-- Final override for link_entities internal callers.
--
-- The generic tenant RPC closure injects assert_business_access(p_business_id)
-- into every authenticated-callable SECURITY DEFINER function with a
-- p_business_id argument. That blanket rewrite unintentionally overwrites the
-- dedicated internal-caller policy from zzzzzzzzzz_link_entities_internal_callers.sql.
-- Event-bus handlers, triggers, cron and service-role edge functions run with
-- no end-user JWT and must be allowed to create derived relationship edges.
-- Browser sessions must still prove membership; anon/public must not execute.
--
-- This migration intentionally sorts after every existing migration so the
-- dedicated policy remains the final definition in a fresh replay.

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
  v_subject text;
BEGIN
  v_subject := nullif(
    coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb ->> 'sub',
    ''
  );

  -- A browser-authenticated caller must be a member of the target business.
  -- Internal server-side execution has no subject and is authorized by the
  -- function's restricted EXECUTE grants, not by a client-supplied business id.
  IF v_subject IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.get_current_staff() cs
    WHERE cs.business_id = p_business_id
  ) THEN
    RETURN;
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

COMMENT ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
IS 'Internal event-bus writer: no-JWT server contexts may create derived edges; authenticated browser callers must be members of the target business.';

REVOKE ALL ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
TO authenticated, service_role;
