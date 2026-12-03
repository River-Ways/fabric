-- Reassert the internal-only relationship graph writer after the generated
-- tenant-RPC guard migration. That migration injects assert_business_access()
-- into SECURITY DEFINER functions with p_business_id parameters. It is valid
-- for browser-facing RPCs, but it breaks this internal event-bus writer:
-- triggers, cron, webhooks and service-role Edge Functions have no user JWT.
--
-- link_entities has no browser caller. Its EXECUTE grant is restricted to
-- service_role; authenticated and anon roles cannot reach it directly.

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
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
BEGIN
  INSERT INTO public.entity_relationships (
    business_id, source_type, source_id, relationship,
    target_type, target_id, origin, confidence, metadata
  )
  VALUES (
    p_business_id, p_source_type, p_source_id, p_relationship,
    p_target_type, p_target_id, p_origin, p_confidence, p_metadata
  )
  ON CONFLICT (business_id, source_type, source_id, relationship, target_type, target_id)
  DO UPDATE SET
    metadata = EXCLUDED.metadata,
    confidence = COALESCE(EXCLUDED.confidence, entity_relationships.confidence);
END;
$function$;

REVOKE ALL ON FUNCTION public.link_entities(
  uuid, text, uuid, text, text, uuid, text, numeric, jsonb
) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.link_entities(
  uuid, text, uuid, text, text, uuid, text, numeric, jsonb
) TO service_role;

COMMENT ON FUNCTION public.link_entities(
  uuid, text, uuid, text, text, uuid, text, numeric, jsonb
) IS 'Internal relationship graph writer. EXECUTE is restricted to service_role so event-bus, trigger, cron and webhook callers can write without a user JWT; browser roles cannot call this RPC directly.';
