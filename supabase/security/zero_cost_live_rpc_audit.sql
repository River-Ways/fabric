-- Zero-cost, read-only Supabase live security inventory.
-- Execute against the intended project using a database role permitted to read
-- pg_catalog. This file contains SELECT statements only; it performs no writes.
--
-- Run the statements individually in SQL tooling if multiple result sets are
-- not displayed by the client.

-- 1. SECURITY DEFINER exposure and search_path summary.
SELECT
  count(*) FILTER (WHERE p.prosecdef) AS security_definer_total,
  count(*) FILTER (
    WHERE p.prosecdef
      AND has_function_privilege('anon', p.oid, 'EXECUTE')
  ) AS anon_executable,
  count(*) FILTER (
    WHERE p.prosecdef
      AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
  ) AS authenticated_executable,
  count(*) FILTER (
    WHERE p.prosecdef
      AND NOT EXISTS (
        SELECT 1
        FROM unnest(coalesce(p.proconfig, ARRAY[]::text[])) AS cfg
        WHERE cfg LIKE 'search_path=%'
      )
  ) AS missing_function_search_path,
  count(*) FILTER (
    WHERE p.prosecdef
      AND EXISTS (
        SELECT 1
        FROM unnest(coalesce(p.proconfig, ARRAY[]::text[])) AS cfg
        WHERE cfg IN ('search_path=', 'search_path=""')
      )
  ) AS explicit_empty_search_path
FROM pg_proc AS p
JOIN pg_namespace AS n ON n.oid = p.pronamespace
WHERE n.nspname = 'public';

-- 2. Every anon-executable SECURITY DEFINER function, by exact signature.
SELECT
  p.oid::regprocedure::text AS function_signature,
  p.proowner::regrole::text AS owner,
  coalesce(array_to_string(p.proconfig, ', '), '(default search_path)') AS function_config,
  has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_execute,
  has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated_execute,
  pg_get_function_result(p.oid) AS result_type,
  pg_get_function_arguments(p.oid) AS arguments,
  pg_get_functiondef(p.oid) AS definition
FROM pg_proc AS p
JOIN pg_namespace AS n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.prosecdef
  AND has_function_privilege('anon', p.oid, 'EXECUTE')
ORDER BY p.proname, p.oid::regprocedure::text;

-- 3. Authenticated-executable SECURITY DEFINER functions.
-- Review by signature; do not treat this inventory as a list of vulnerabilities.
SELECT
  p.oid::regprocedure::text AS function_signature,
  coalesce(array_to_string(p.proconfig, ', '), '(default search_path)') AS function_config,
  pg_get_function_result(p.oid) AS result_type,
  pg_get_function_arguments(p.oid) AS arguments,
  has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated_execute
FROM pg_proc AS p
JOIN pg_namespace AS n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.prosecdef
  AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
ORDER BY p.proname, p.oid::regprocedure::text;

-- 4. RLS-enabled public tables with no policies and their effective direct
-- privileges. Empty policy sets can be intentional deny-all; verify grants.
SELECT
  c.oid::regclass::text AS table_name,
  c.relrowsecurity AS rls_enabled,
  count(pol.oid) AS policy_count,
  has_table_privilege('anon', c.oid, 'SELECT') AS anon_select,
  has_table_privilege('anon', c.oid, 'INSERT') AS anon_insert,
  has_table_privilege('authenticated', c.oid, 'SELECT') AS authenticated_select,
  has_table_privilege('authenticated', c.oid, 'INSERT') AS authenticated_insert,
  has_table_privilege('authenticated', c.oid, 'UPDATE') AS authenticated_update,
  has_table_privilege('authenticated', c.oid, 'DELETE') AS authenticated_delete
FROM pg_class AS c
JOIN pg_namespace AS n ON n.oid = c.relnamespace
LEFT JOIN pg_policy AS pol ON pol.polrelid = c.oid
WHERE n.nspname = 'public'
  AND c.relkind IN ('r', 'p')
  AND c.relrowsecurity
GROUP BY c.oid, c.relrowsecurity
HAVING count(pol.oid) = 0
ORDER BY table_name;

-- 5. Migration ledger identity and content fingerprints.
-- IMPORTANT: schema_migrations.version is the applied ledger version, not
-- necessarily the filename prefix in supabase/migrations. Use name and the
-- recorded statements payload for reconciliation; do not compare timestamps
-- to filename prefixes as if they were the same identifier.
SELECT
  version,
  name,
  coalesce(array_length(statements, 1), 0) AS statement_count,
  md5(coalesce(array_to_string(statements, E'\n'), '')) AS statements_md5,
  CASE WHEN coalesce(array_length(statements, 1), 0) = 1 THEN
    encode(digest(
      convert_to('blob ' || octet_length(statements[1])::text, 'UTF8') ||
      decode('00', 'hex') || convert_to(statements[1], 'UTF8'),
      'sha1'
    ), 'hex')
  END AS git_blob_sha
FROM supabase_migrations.schema_migrations
ORDER BY version;
