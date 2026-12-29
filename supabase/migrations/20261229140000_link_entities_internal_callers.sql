-- Preserve internal event-bus reachability without weakening browser tenant isolation.
--
-- link_entities is called by handler_derive_relationships during trusted
-- server-side event dispatch (webhooks, cron and database triggers). Those
-- callers intentionally have no end-user JWT. The generic tenant guard
-- injected by the earlier RPC closure incorrectly required a staff membership
-- for every call, causing internal graph writes to be silently skipped or
-- rejected. Browser callers still must prove membership when JWT sub exists.
--
-- This migration is timestamped so an already-migrated database receives the
-- correction; the generic tenant-guard closure also explicitly excludes this
-- function so fresh migration replays retain the same contract.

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
  v_has_user_claims boolean;
BEGIN
  v_has_user_claims :=
    (COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'sub')
    IS NOT NULL;

  IF v_has_user_claims AND NOT EXISTS (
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

REVOKE ALL ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  TO authenticated, service_role;

COMMENT ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb) IS
  'Trusted internal event dispatch may write without an end-user JWT; browser callers must belong to the target business.';
