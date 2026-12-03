-- Keep the relationship-graph writer internal-only after the generated
-- tenant-RPC guard migration. The event bus, cron, triggers, webhooks and
-- service-role Edge Functions are trusted server-side callers; there is no
-- browser-facing caller for this function.
--
-- process_business_event is SECURITY DEFINER and dispatches the internal
-- handler. The function owner can invoke this writer, while service_role is
-- explicitly granted EXECUTE for trusted server-side functions. Browser roles
-- must not be able to create or rewrite arbitrary relationship edges.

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

REVOKE ALL ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  TO service_role;

COMMENT ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  IS 'Internal relationship graph writer. Only trusted service_role and the function owner may execute it; browser roles cannot call this RPC directly.';
