-- Internal context-graph writer authorization and tenant endpoint validation.
--
-- Ordering is intentional: this 60-character z-prefix sorts after the existing
-- zzz migration closures, including zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql.
-- Do not shorten the prefix: that closure otherwise re-injects the unconditional
-- assert_business_access guard and blocks service-role event-bus relationship writes.
--
-- The internal writer is not a public RPC. service_role and trusted SQL callers
-- may write, authenticated request context must pass assert_business_access, and
-- every source/target endpoint must belong to the same business_id.

CREATE OR REPLACE FUNCTION public.entity_relationship_endpoint_in_business(
  p_entity_type text,
  p_entity_id uuid,
  p_business_id uuid
)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_type text := lower(btrim(COALESCE(p_entity_type, '')));
BEGIN
  IF p_entity_id IS NULL OR p_business_id IS NULL THEN
    RETURN FALSE;
  END IF;

  IF v_type IN ('customer', 'client', 'contact') THEN
    RETURN EXISTS (
      SELECT 1 FROM public.contacts
      WHERE id = p_entity_id AND business_id = p_business_id
    ) OR EXISTS (
      SELECT 1 FROM public.clients
      WHERE id = p_entity_id AND business_id = p_business_id
    );
  ELSIF v_type = 'deal' THEN
    RETURN EXISTS (SELECT 1 FROM public.deals WHERE id = p_entity_id AND business_id = p_business_id);
  ELSIF v_type = 'invoice' THEN
    RETURN EXISTS (SELECT 1 FROM public.invoices WHERE id = p_entity_id AND business_id = p_business_id);
  ELSIF v_type = 'payment' THEN
    RETURN EXISTS (SELECT 1 FROM public.payments WHERE id = p_entity_id AND business_id = p_business_id);
  ELSIF v_type IN ('staff', 'employee') THEN
    RETURN EXISTS (SELECT 1 FROM public.staff WHERE id = p_entity_id AND business_id = p_business_id);
  ELSIF v_type = 'business' THEN
    RETURN EXISTS (SELECT 1 FROM public.businesses WHERE id = p_entity_id AND id = p_business_id);
  ELSIF v_type = 'lead' THEN
    RETURN EXISTS (SELECT 1 FROM public.leads WHERE id = p_entity_id AND business_id = p_business_id);
  ELSIF v_type = 'task' THEN
    RETURN EXISTS (SELECT 1 FROM public.tasks WHERE id = p_entity_id AND business_id = p_business_id);
  ELSIF v_type = 'product' THEN
    RETURN EXISTS (SELECT 1 FROM public.products WHERE id = p_entity_id AND business_id = p_business_id);
  ELSIF v_type = 'service' THEN
    RETURN EXISTS (SELECT 1 FROM public.services WHERE id = p_entity_id AND business_id = p_business_id);
  ELSIF v_type = 'asset' THEN
    RETURN EXISTS (SELECT 1 FROM public.assets WHERE id = p_entity_id AND business_id = p_business_id);
  ELSIF v_type = 'appointment' THEN
    RETURN EXISTS (SELECT 1 FROM public.appointments WHERE id = p_entity_id AND business_id = p_business_id);
  ELSIF v_type = 'document' THEN
    RETURN EXISTS (SELECT 1 FROM public.documents WHERE id = p_entity_id AND business_id = p_business_id);
  ELSIF v_type = 'project' THEN
    RETURN EXISTS (SELECT 1 FROM public.projects WHERE id = p_entity_id AND business_id = p_business_id);
  ELSIF v_type = 'purchase_order' THEN
    RETURN EXISTS (SELECT 1 FROM public.purchase_orders WHERE id = p_entity_id AND business_id = p_business_id);
  ELSIF v_type IN ('vendor', 'supplier') THEN
    RETURN EXISTS (SELECT 1 FROM public.vendors WHERE id = p_entity_id AND business_id = p_business_id);
  END IF;

  -- Unknown entity types fail closed; add a reviewed mapping before use.
  RETURN FALSE;
END;
$function$;

REVOKE ALL ON FUNCTION public.entity_relationship_endpoint_in_business(text, uuid, uuid)
  FROM PUBLIC, anon, authenticated, service_role;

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
SET search_path = ''
AS $function$
DECLARE
  v_claims jsonb;
  v_role text;
  v_subject text;
BEGIN
  v_claims := COALESCE(
    NULLIF(current_setting('request.jwt.claims', true), ''),
    '{}'
  )::jsonb;
  v_role := COALESCE(
    NULLIF(v_claims->>'role', ''),
    NULLIF(current_setting('request.jwt.claim.role', true), '')
  );
  v_subject := NULLIF(v_claims->>'sub', '');

  -- service_role is the event-bus/edge-function caller. A normal user request
  -- must prove business membership. Only trusted direct database sessions may
  -- use the no-claims path; an anonymous PostgREST role is never treated as
  -- an internal caller.
  IF v_role = 'service_role' THEN
    NULL;
  ELSIF v_role = 'authenticated' OR v_subject IS NOT NULL THEN
    PERFORM public.assert_business_access(p_business_id);
  ELSIF v_role IS NOT NULL THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  ELSIF session_user IN ('postgres', 'supabase_admin', 'service_role') THEN
    NULL;
  ELSE
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_business_id IS NULL
     OR p_source_id IS NULL
     OR p_target_id IS NULL
     OR NULLIF(btrim(p_source_type), '') IS NULL
     OR NULLIF(btrim(p_target_type), '') IS NULL
     OR NULLIF(btrim(p_relationship), '') IS NULL THEN
    RAISE EXCEPTION 'INVALID_ENTITY_RELATIONSHIP' USING ERRCODE = '22023';
  END IF;

  IF NOT public.entity_relationship_endpoint_in_business(
    p_source_type, p_source_id, p_business_id
  ) THEN
    RAISE EXCEPTION 'SOURCE_ENTITY_NOT_IN_BUSINESS' USING ERRCODE = '42501';
  END IF;

  IF NOT public.entity_relationship_endpoint_in_business(
    p_target_type, p_target_id, p_business_id
  ) THEN
    RAISE EXCEPTION 'TARGET_ENTITY_NOT_IN_BUSINESS' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.entity_relationships (
    business_id, source_type, source_id, relationship,
    target_type, target_id, origin, confidence, metadata
  )
  VALUES (
    p_business_id, p_source_type, p_source_id, p_relationship,
    p_target_type, p_target_id, p_origin, p_confidence,
    COALESCE(p_metadata, '{}'::jsonb)
  )
  ON CONFLICT (business_id, source_type, source_id, relationship, target_type, target_id)
  DO UPDATE SET
    metadata = EXCLUDED.metadata,
    confidence = COALESCE(EXCLUDED.confidence, public.entity_relationships.confidence);
END;
$function$;

REVOKE ALL ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  TO service_role;

COMMENT ON FUNCTION public.entity_relationship_endpoint_in_business(text, uuid, uuid) IS
  'Private allowlisted tenant-ownership check for context-graph endpoints; unknown entity types fail closed.';

COMMENT ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb) IS
  'Internal context-graph writer: service_role/trusted SQL callers are allowed, authenticated request context is membership-checked, and both endpoints must belong to p_business_id.';
