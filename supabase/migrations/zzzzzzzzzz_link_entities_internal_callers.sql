-- Internal relationship-graph writer.
--
-- This RPC is called by trusted event-bus handlers and server-side workflows.
-- It is not a browser API: authenticated and anonymous roles must not execute
-- it directly. Keeping the writer service-role-only preserves the production
-- boundary and allows trusted no-JWT event/cron/edge callers to create edges.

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

COMMENT ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  IS 'Internal relationship graph writer. EXECUTE is restricted to service_role; browser roles cannot call this RPC directly.';

REVOKE ALL ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  TO service_role;
