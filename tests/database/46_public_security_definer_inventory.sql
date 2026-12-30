-- ============================================================================
-- Public SECURITY DEFINER and exposed-schema security inventory
-- ============================================================================
-- This is a structural regression test, not a substitute for tenant-behavior
-- tests (04, 32, 35, 40, 43, 44, etc.).
--
-- It locks down the intended canonical post-migration shape. The live production project was separately checked and currently fails this test until the pending public-booking lockdown migration is applied:
--   * every public table has RLS enabled;
--   * every public view is SECURITY INVOKER;
--   * every public SECURITY DEFINER function fixes search_path;
--   * anon can execute only the explicitly reviewed public/pre-auth RPCs;
--   * token-based public RPCs retain a minimum bearer-token length guard;
--   * security_audit_log remains inaccessible to anon/authenticated clients.
--
-- Run after the complete migration chain:
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/46_public_security_definer_inventory.sql
--
-- This file reads PostgreSQL catalogs only. It does not inspect or mutate
-- customer rows and performs no schema or privilege changes.
-- ============================================================================

DO $inventory$
DECLARE
  v_unexpected_anon text[];
  v_missing_anon text[];
  v_tables_without_rls text[];
  v_views_without_invoker text[];
  v_definers_without_search_path text[];
  v_token_guards_missing text[];
BEGIN
  WITH expected(name, args) AS (
    VALUES
      ('accept_portal_invitation', 'p_token text'),
      ('book_appointment_by_slug', 'p_business_slug text, p_service_id uuid, p_name text, p_email text, p_start_time timestamp with time zone, p_phone text, p_notes text, p_staff_id uuid'),
      ('convert_currency', 'p_amount numeric, p_from_currency text, p_to_currency text'),
      ('decline_signature', 'p_token text'),
      ('get_enabled_sso_providers', 'p_business_slug text'),
      ('get_exchange_rate', 'p_from_currency text, p_to_currency text'),
      ('get_pricing_tiers', ''),
      ('get_public_booking_availability', 'p_business_slug text, p_service_id uuid, p_day_start timestamp with time zone, p_day_end timestamp with time zone, p_staff_id uuid'),
      ('get_public_booking_page', 'p_business_slug text'),
      ('get_public_regional_pricing', 'p_country_code text, p_billing_cycle text'),
      ('get_quote_by_token', 'p_token text'),
      ('get_signature_request_by_token', 'p_token text'),
      ('mark_signature_viewed', 'p_token text'),
      ('record_signature', 'p_token text, p_signature_image_url text, p_ip_address inet, p_user_agent text'),
      ('respond_to_quote', 'p_token text, p_accept boolean'),
      ('verify_portal_session', 'p_token text')
  ),
  actual AS (
    SELECT p.proname AS name,
           pg_get_function_identity_arguments(p.oid) AS args
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prosecdef
      AND has_function_privilege('anon', p.oid, 'EXECUTE')
      AND p.oid IS DISTINCT FROM to_regprocedure('public.get_public_country_options()')
  ),
  unexpected AS (
    SELECT name, args FROM actual
    EXCEPT
    SELECT name, args FROM expected
  ),
  missing AS (
    SELECT name, args FROM expected
    EXCEPT
    SELECT name, args FROM actual
  )
  SELECT
    (SELECT array_agg(name || '(' || args || ')' ORDER BY name, args) FROM unexpected),
    (SELECT array_agg(name || '(' || args || ')' ORDER BY name, args) FROM missing)
  INTO v_unexpected_anon, v_missing_anon;

  IF COALESCE(cardinality(v_unexpected_anon), 0) > 0 THEN
    RAISE EXCEPTION 'TEST FAIL: unexpected anon-executable SECURITY DEFINER RPCs: %', v_unexpected_anon;
  END IF;
  IF COALESCE(cardinality(v_missing_anon), 0) > 0 THEN
    RAISE EXCEPTION 'TEST FAIL: expected public/pre-auth SECURITY DEFINER RPCs are missing or no longer anon-executable: %', v_missing_anon;
  END IF;
  IF to_regprocedure('public.get_public_country_options()') IS NOT NULL
     AND (NOT has_function_privilege('anon', 'public.get_public_country_options()', 'EXECUTE')
       OR NOT has_function_privilege('authenticated', 'public.get_public_country_options()', 'EXECUTE')) THEN
    RAISE EXCEPTION 'TEST FAIL: optional public country-options RPC lost its reviewed anon/authenticated contract';
  END IF;
  RAISE NOTICE 'ok: anon SECURITY DEFINER RPC surface matches the reviewed allowlist (optional country-options RPC checked when installed)';

  SELECT array_agg(c.relname ORDER BY c.relname)
  INTO v_tables_without_rls
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind IN ('r', 'p')
    AND NOT c.relrowsecurity;

  IF COALESCE(cardinality(v_tables_without_rls), 0) > 0 THEN
    RAISE EXCEPTION 'TEST FAIL: public tables without RLS: %', v_tables_without_rls;
  END IF;
  RAISE NOTICE 'ok: every public table has row-level security enabled';

  SELECT array_agg(c.relname ORDER BY c.relname)
  INTO v_views_without_invoker
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind IN ('v', 'm')
    AND NOT COALESCE(c.reloptions @> ARRAY['security_invoker=true'], false);

  IF COALESCE(cardinality(v_views_without_invoker), 0) > 0 THEN
    RAISE EXCEPTION 'TEST FAIL: public views without security_invoker=true: %', v_views_without_invoker;
  END IF;
  RAISE NOTICE 'ok: every public view is SECURITY INVOKER';

  SELECT array_agg(p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')' ORDER BY p.proname)
  INTO v_definers_without_search_path
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.prosecdef
    AND (
      p.proconfig IS NULL
      OR NOT EXISTS (
        SELECT 1 FROM unnest(p.proconfig) AS setting
        WHERE setting LIKE 'search_path=%'
      )
    );

  IF COALESCE(cardinality(v_definers_without_search_path), 0) > 0 THEN
    RAISE EXCEPTION 'TEST FAIL: SECURITY DEFINER functions without a fixed search_path: %', v_definers_without_search_path;
  END IF;
  RAISE NOTICE 'ok: every public SECURITY DEFINER function fixes search_path';

  SELECT array_agg(p.proname ORDER BY p.proname)
  INTO v_token_guards_missing
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.prosecdef
    AND p.proname IN (
      'accept_portal_invitation',
      'decline_signature',
      'get_quote_by_token',
      'get_signature_request_by_token',
      'mark_signature_viewed',
      'record_signature',
      'respond_to_quote',
      'verify_portal_session'
    )
    AND p.prosrc !~* 'length\s*\(\s*btrim\s*\(\s*p_token\s*\)\s*\)\s*<\s*32';

  IF COALESCE(cardinality(v_token_guards_missing), 0) > 0 THEN
    RAISE EXCEPTION 'TEST FAIL: token-based public RPCs missing minimum token-length guard: %', v_token_guards_missing;
  END IF;
  RAISE NOTICE 'ok: all eight token-based public RPCs enforce the minimum token-length guard';

  IF EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = 'security_audit_log') THEN
    RAISE EXCEPTION 'TEST FAIL: security_audit_log unexpectedly has client-facing policies; review before changing its deny-all posture';
  END IF;

  IF has_table_privilege('anon', 'public.security_audit_log', 'SELECT')
     OR has_table_privilege('anon', 'public.security_audit_log', 'INSERT')
     OR has_table_privilege('anon', 'public.security_audit_log', 'UPDATE')
     OR has_table_privilege('anon', 'public.security_audit_log', 'DELETE')
     OR has_table_privilege('authenticated', 'public.security_audit_log', 'SELECT')
     OR has_table_privilege('authenticated', 'public.security_audit_log', 'INSERT')
     OR has_table_privilege('authenticated', 'public.security_audit_log', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.security_audit_log', 'DELETE') THEN
    RAISE EXCEPTION 'TEST FAIL: client role has direct privileges on security_audit_log';
  END IF;
  RAISE NOTICE 'ok: security_audit_log remains deny-all for anon/authenticated';
END
$inventory$;
