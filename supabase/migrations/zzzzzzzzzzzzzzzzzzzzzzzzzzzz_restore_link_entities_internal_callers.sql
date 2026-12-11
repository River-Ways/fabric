-- Restore the internal relationship-graph writer after the generated
-- tenant-RPC closure migration.
--
-- The earlier zzzzzzzzzz_link_entities_internal_callers.sql correctly permits
-- server-side/no-JWT event-bus callers while requiring membership for browser
-- callers. The later zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql
-- dynamically injects assert_business_access(p_business_id) into every
-- SECURITY DEFINER function with a business_id parameter. That blanket rewrite
-- reintroduced the original defect and blocked DealWon/EmployeeJoined handlers.
--
-- Keep the tenant boundary: authenticated callers must be members, while only
-- trusted internal roles can reach the no-JWT path. PUBLIC and anon stay revoked.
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
  v_user_id uuid;
BEGIN
  v_claims := coalesce(
    nullif(current_setting('request.jwt.claims', true), '')::jsonb,
    '{}'::jsonb
  );
  v_user_id := nullif(v_claims->>'sub', '')::uuid;

  -- Authenticated browser callers must belong to the target business.
  -- Service-role/trigger/cron callers carry no user subject and are authorized
  -- by their restricted EXECUTE grant, not by a client-supplied business id.
  IF v_user_id IS NOT NULL AND NOT EXISTS (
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
    metadata = excluded.metadata,
    confidence = coalesce(excluded.confidence, entity_relationships.confidence);
END;
$fn$;

COMMENT ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb) IS
  'Internal event-bus writer: no-JWT service callers are permitted by restricted EXECUTE grants; authenticated browser callers must belong to the target business.';

REVOKE ALL ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  TO authenticated, service_role;
