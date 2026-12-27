-- Reassert the internal-caller contract for link_entities AFTER the
-- tenant-RPC hardening migration.
--
-- ROOT CAUSE:
-- 20260916193000_security_business_rpc_authorization_hardening.sql and the
-- final zzz...tenant_rpc_authorization_closure.sql dynamically inject
-- assert_business_access(p_business_id) into SECURITY DEFINER functions that
-- accept p_business_id. That blanket injection overwrites the deliberate
-- no-JWT internal-caller branch from
-- zzzzzzzzzz_link_entities_internal_callers.sql.
--
-- The CI cross-module journey proved the regression: the event-bus handler
-- reached link_entities(), which raised NOT_AUTHORIZED from
-- assert_business_access() even though the caller was an internal no-JWT
-- context. CRM -> graph/Finance and employee lifecycle journeys then produced
-- no relationship edges.
--
-- This migration sorts AFTER the tenant-RPC closure (23 leading z characters
-- versus 22), so it restores the intended function body as the final
-- definition. It does NOT relax authenticated-user tenant isolation:
--   * no-JWT internal callers (service-role/trigger/cron/webhook) may write;
--   * callers presenting a user subject must be members of p_business_id;
--   * PUBLIC and anon cannot execute the writer;
--   * authenticated and service_role retain explicit execute grants.
--
-- No production database is changed by committing this migration. It is
-- applied only through the normal, separately approved migration process.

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
  v_role text;
  v_has_user_claims boolean;
BEGIN
  v_claims := coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb;
  v_role := v_claims->>'role';

  -- Only an empty claim set or an explicit service_role token is an internal
  -- caller. An anon JWT has no sub, but it is still a browser identity and
  -- must never inherit the no-JWT internal bypass.
  v_has_user_claims := v_claims <> '{}'::jsonb AND v_role IS DISTINCT FROM 'service_role';

  IF v_has_user_claims THEN
    IF NOT EXISTS (
      SELECT 1
      FROM public.get_current_staff() cs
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
  'Relationship graph writer. Internal no-JWT callers are allowed; JWT-bearing callers must belong to the target business. PUBLIC and anon execution are revoked.';

REVOKE ALL ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  TO authenticated, service_role;

DO $assert$
DECLARE
  v_source text;
BEGIN
  SELECT prosrc INTO v_source
  FROM pg_proc
  WHERE oid = 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)'::regprocedure;

  IF v_source ILIKE '%assert_business_access%' THEN
    RAISE EXCEPTION 'link_entities internal-caller guard was overwritten by tenant RPC injection';
  END IF;

  IF v_source NOT ILIKE '%current_setting%' OR v_source NOT ILIKE '%get_current_staff%' THEN
    RAISE EXCEPTION 'link_entities no-JWT/member guard contract is incomplete';
  END IF;

  IF has_function_privilege('anon', 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute link_entities';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated role must retain guarded link_entities execution';
  END IF;

  IF NOT has_function_privilege('service_role', 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role must retain internal link_entities execution';
  END IF;
END;
$assert$;
