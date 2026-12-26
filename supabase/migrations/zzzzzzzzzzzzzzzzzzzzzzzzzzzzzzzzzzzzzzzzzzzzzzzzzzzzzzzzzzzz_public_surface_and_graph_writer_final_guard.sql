-- Final security closure. This migration intentionally sorts after the
-- existing 50-z seed_ai_roles_admin_guard migration and every earlier
-- tenant/RLS closure. It reasserts the effective graph-writer definition and
-- verifies the complete client-exposed public table/view boundary.
--
-- The 28-z link_entities_internal_callers_reclosure migration is the winning
-- pre-existing definition and overrides the earlier 12-z implementation.
-- Keep this final definition after it; do not edit historical migrations.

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
  v_raw_claims text;
  v_legacy_sub text;
  v_legacy_role text;
  v_claim_sub uuid;
  v_claim_role text;
  v_trusted_internal boolean := false;
BEGIN
  -- A genuinely absent user identity is reserved for internal server-side
  -- callers. Supabase service-role requests carry a signed JWT too, so
  -- explicitly recognize role=service_role. Every ordinary user-JWT context
  -- must prove membership in the target business.
  v_raw_claims := current_setting('request.jwt.claims', true);
  v_legacy_sub := current_setting('request.jwt.claim.sub', true);
  v_legacy_role := current_setting('request.jwt.claim.role', true);

  IF v_raw_claims IS NOT NULL AND v_raw_claims <> '' THEN
    BEGIN
      v_claim_role := nullif((v_raw_claims::jsonb)->>'role', '');
      IF v_claim_role = 'service_role' THEN
        v_trusted_internal := true;
      ELSE
        v_claim_sub := nullif((v_raw_claims::jsonb)->>'sub', '')::uuid;
      END IF;
    EXCEPTION WHEN OTHERS THEN
      -- Malformed JSON or a malformed subject is a client context, not an
      -- internal caller. Fail closed without attempting the insert.
      RETURN;
    END;
  ELSIF v_legacy_role = 'service_role' THEN
    v_trusted_internal := true;
  ELSIF v_legacy_sub IS NOT NULL AND v_legacy_sub <> '' THEN
    BEGIN
      v_claim_sub := v_legacy_sub::uuid;
    EXCEPTION WHEN OTHERS THEN
      RETURN;
    END;
  END IF;

  IF NOT v_trusted_internal
     AND (
       coalesce(v_raw_claims, '') <> ''
       OR coalesce(v_legacy_sub, '') <> ''
       OR coalesce(v_legacy_role, '') <> ''
     )
     AND (
       v_claim_sub IS NULL
       OR NOT EXISTS (
         SELECT 1
           FROM public.staff s
          WHERE s.user_id = v_claim_sub
            AND s.business_id = p_business_id
            AND coalesce(s.is_active, true)
            AND coalesce(s.active, true)
       )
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
  'Create or update a relationship edge in the context graph. Trusted no-user-identity and signed service_role callers are authorized; user-JWT callers must be members of the target business.';

-- Migration 041 granted ALL table privileges on these four tables to
-- anon/authenticated. Later CRUD-only grants did not remove those older
-- TRUNCATE/REFERENCES/TRIGGER privileges. Keep the intended RLS-gated CRUD
-- grants, but remove the three non-CRUD capabilities from browser roles.
REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLE public.businesses
  FROM PUBLIC, anon, authenticated;
REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLE public.staff
  FROM PUBLIC, anon, authenticated;
REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLE public.business_branding
  FROM PUBLIC, anon, authenticated;
REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLE public.user_xp
  FROM PUBLIC, anon, authenticated;

-- The only application caller is handler_derive_relationships(), a
-- SECURITY DEFINER event-bus handler. There is no frontend caller. Keep the
-- writer out of the browser RPC surface entirely; the membership guard above
-- remains defense-in-depth for trusted server-side callers carrying user JWTs.
REVOKE ALL ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  TO service_role;

DO $verify_graph_writer$
DECLARE
  v_oid regprocedure := 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)'::regprocedure;
  v_definition text;
BEGIN
  IF has_function_privilege('authenticated', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must not have direct EXECUTE on link_entities';
  END IF;
  IF has_function_privilege('anon', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not have direct EXECUTE on link_entities';
  END IF;
  IF NOT has_function_privilege('service_role', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role must retain EXECUTE on link_entities';
  END IF;

  SELECT pg_get_functiondef(v_oid) INTO v_definition;
  IF position('request.jwt.claims' IN v_definition) = 0
     OR position('request.jwt.claim.sub' IN v_definition) = 0
     OR position('service_role' IN v_definition) = 0
     OR position('public.staff' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'link_entities final JWT and tenant-membership guard is not installed';
  END IF;
END
$verify_graph_writer$;

DO $verify_public_surface$
DECLARE
  v_unsafe_tables text;
  v_noncrud_grants text;
  v_unsafe_views text;
  v_missing_views text;
BEGIN
  SELECT string_agg(c.relname, ', ' ORDER BY c.relname)
    INTO v_unsafe_tables
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public'
     AND c.relkind IN ('r', 'p', 'f')
     AND (
       has_table_privilege('anon', c.oid, 'SELECT')
       OR has_table_privilege('anon', c.oid, 'INSERT')
       OR has_table_privilege('anon', c.oid, 'UPDATE')
       OR has_table_privilege('anon', c.oid, 'DELETE')
       OR has_table_privilege('authenticated', c.oid, 'SELECT')
       OR has_table_privilege('authenticated', c.oid, 'INSERT')
       OR has_table_privilege('authenticated', c.oid, 'UPDATE')
       OR has_table_privilege('authenticated', c.oid, 'DELETE')
     )
     AND NOT c.relrowsecurity;

  IF v_unsafe_tables IS NOT NULL THEN
    RAISE EXCEPTION
      'Public tables exposed to client roles must enable row-level security: %',
      v_unsafe_tables;
  END IF;

  SELECT string_agg(c.relname, ', ' ORDER BY c.relname)
    INTO v_noncrud_grants
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public'
     AND c.relkind IN ('r', 'p', 'f')
     AND (
       has_table_privilege('anon', c.oid, 'TRUNCATE')
       OR has_table_privilege('anon', c.oid, 'REFERENCES')
       OR has_table_privilege('anon', c.oid, 'TRIGGER')
       OR has_table_privilege('authenticated', c.oid, 'TRUNCATE')
       OR has_table_privilege('authenticated', c.oid, 'REFERENCES')
       OR has_table_privilege('authenticated', c.oid, 'TRIGGER')
     );

  IF v_noncrud_grants IS NOT NULL THEN
    RAISE EXCEPTION
      'Browser roles must never have TRUNCATE, REFERENCES, or TRIGGER on public relations: %',
      v_noncrud_grants;
  END IF;

  SELECT string_agg(c.relname, ', ' ORDER BY c.relname)
    INTO v_unsafe_views
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public'
     AND c.relkind IN ('v', 'm')
     AND (
       has_table_privilege('anon', c.oid, 'SELECT')
       OR has_table_privilege('authenticated', c.oid, 'SELECT')
     )
     AND (
       c.relkind = 'm'
       OR NOT coalesce(c.reloptions, ARRAY[]::text[]) @> ARRAY['security_invoker=true']
     );

  IF v_unsafe_views IS NOT NULL THEN
    RAISE EXCEPTION
      'Public views exposed to client roles must set security_invoker=true: %',
      v_unsafe_views;
  END IF;

  SELECT string_agg(required.view_name, ', ' ORDER BY required.view_name)
    INTO v_missing_views
    FROM (VALUES
      ('approval_requests'),
      ('entity_freshness_status'),
      ('forecast_integrity'),
      ('pre_call_briefing'),
      ('smart_call_list'),
      ('unified_maintenance')
    ) AS required(view_name)
   WHERE NOT EXISTS (
     SELECT 1
       FROM pg_class c
       JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public'
        AND c.relname = required.view_name
        AND c.relkind = 'v'
        AND coalesce(c.reloptions, ARRAY[]::text[]) @> ARRAY['security_invoker=true']
   );

  IF v_missing_views IS NOT NULL THEN
    RAISE EXCEPTION
      'Canonical public views missing or not configured with security_invoker=true: %',
      v_missing_views;
  END IF;
END
$verify_public_surface$;

NOTIFY pgrst, 'reload schema';
