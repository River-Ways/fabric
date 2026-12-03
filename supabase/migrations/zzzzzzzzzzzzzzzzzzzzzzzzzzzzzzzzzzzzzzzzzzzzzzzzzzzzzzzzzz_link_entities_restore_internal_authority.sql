-- Reassert the internal-caller exception after the generated tenant-RPC
-- guard migration. The latter scans every SECURITY DEFINER RPC with a
-- p_business_id argument and injects assert_business_access(), which is
-- correct for browser RPCs but breaks this event-bus writer: triggers, cron,
-- webhooks, and service-role edge functions intentionally have no JWT.
--
-- This function is not a browser-facing tenant bypass. PUBLIC and anon are
-- revoked; authenticated browser callers still prove membership through
-- get_current_staff(). Internal server-side callers are authorized by their
-- trusted execution context and do not present a JWT.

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
  v_claims jsonb;
  v_subject text;
BEGIN
  v_claims := coalesce(
    nullif(current_setting('request.jwt.claims', true), '')::jsonb,
    '{}'::jsonb
  );
  v_subject := v_claims->>'sub';

  -- JWT-bearing browser calls must belong to the target tenant.
  -- No-JWT calls are restricted by EXECUTE grants to trusted server roles.
  IF v_subject IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1
      FROM public.get_current_staff() AS current_staff
      WHERE current_staff.business_id = p_business_id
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
$function$;

REVOKE ALL ON FUNCTION public.link_entities(
  uuid, text, uuid, text, text, uuid, text, numeric, jsonb
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.link_entities(
  uuid, text, uuid, text, text, uuid, text, numeric, jsonb
) TO authenticated, service_role;

COMMENT ON FUNCTION public.link_entities(
  uuid, text, uuid, text, text, uuid, text, numeric, jsonb
) IS 'Relationship graph writer: JWT-bearing browser calls require active membership in the target business; trusted no-JWT server-side event, cron, webhook, and service-role callers are allowed. PUBLIC and anon execution are revoked.';
