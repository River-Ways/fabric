-- ============================================================================
-- Social OAuth credential isolation and publisher state contract
-- Run after the social token isolation migration:
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/44_social_token_isolation.sql
-- ============================================================================
BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;
CREATE OR REPLACE FUNCTION tests.assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

SELECT tests.assert_true(
  NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'social_integrations'
      AND column_name IN ('access_token_encrypted', 'refresh_token_encrypted')
  ),
  'provider credentials are no longer columns on the PostgREST-exposed integration table'
);

SELECT tests.assert_true(
  to_regclass('social_private.social_integration_secrets') IS NOT NULL,
  'encrypted provider credentials have a dedicated non-public storage table'
);

SELECT tests.assert_true(
  NOT has_schema_privilege('anon', 'social_private', 'USAGE')
  AND NOT has_schema_privilege('authenticated', 'social_private', 'USAGE')
  AND has_schema_privilege('service_role', 'social_private', 'USAGE'),
  'only the service role can address the private social credential schema'
);

SELECT tests.assert_true(
  NOT has_table_privilege('anon', 'social_private.social_integration_secrets', 'SELECT')
  AND NOT has_table_privilege('authenticated', 'social_private.social_integration_secrets', 'SELECT')
  AND has_table_privilege('service_role', 'social_private.social_integration_secrets', 'SELECT'),
  'only the service role can read stored provider credentials'
);

SELECT tests.assert_true(
  NOT has_function_privilege('anon', 'public.social_get_integration_secret(uuid)', 'EXECUTE')
  AND NOT has_function_privilege('authenticated', 'public.social_get_integration_secret(uuid)', 'EXECUTE')
  AND has_function_privilege('service_role', 'public.social_get_integration_secret(uuid)', 'EXECUTE'),
  'credential retrieval RPC is restricted to the service role'
);

SELECT tests.assert_true(
  NOT has_function_privilege('anon', 'public.social_store_integration_secret(uuid,text,text,timestamp with time zone)', 'EXECUTE')
  AND NOT has_function_privilege('authenticated', 'public.social_store_integration_secret(uuid,text,text,timestamp with time zone)', 'EXECUTE')
  AND has_function_privilege('service_role', 'public.social_store_integration_secret(uuid,text,text,timestamp with time zone)', 'EXECUTE'),
  'credential storage RPC is restricted to the service role'
);

SELECT tests.assert_true(
  to_regclass('social_private.social_oauth_states') IS NOT NULL,
  'OAuth state is stored in the private schema rather than in a browser-readable table'
);

SELECT tests.assert_true(
  NOT has_function_privilege('anon', 'public.social_create_oauth_state(text,uuid,uuid,timestamp with time zone)', 'EXECUTE')
  AND NOT has_function_privilege('authenticated', 'public.social_create_oauth_state(text,uuid,uuid,timestamp with time zone)', 'EXECUTE')
  AND has_function_privilege('service_role', 'public.social_create_oauth_state(text,uuid,uuid,timestamp with time zone)', 'EXECUTE')
  AND NOT has_function_privilege('authenticated', 'public.social_consume_oauth_state(text)', 'EXECUTE')
  AND has_function_privilege('service_role', 'public.social_consume_oauth_state(text)', 'EXECUTE'),
  'OAuth state creation and consumption are restricted to server-side functions'
);

SELECT tests.assert_true(
  (SELECT count(*) = 4 FROM pg_policies
   WHERE schemaname = 'public'
     AND tablename = 'social_integrations'
     AND policyname IN (
       'social_integrations_business_staff_select',
       'social_integrations_business_admin_insert',
       'social_integrations_business_admin_update',
       'social_integrations_business_admin_delete'
     )),
  'social integration metadata has explicit staff-read and admin-write policies'
);

SELECT tests.assert_true(
  EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.social_posts'::regclass
      AND contype = 'c'
      AND pg_get_constraintdef(oid) LIKE '%review_required%'
      AND pg_get_constraintdef(oid) LIKE '%publishing%'
  ),
  'social posts support publishing and manual reconciliation states'
);

ROLLBACK;
