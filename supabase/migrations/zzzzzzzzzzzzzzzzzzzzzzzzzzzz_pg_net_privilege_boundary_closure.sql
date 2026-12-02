-- pg_net privilege boundary closure.
--
-- Production catalog inspection found that pg_net 0.20.4 exposed its request
-- queue and response table to PUBLIC with ALL table privileges, and exposed
-- every net.http_* routine to PUBLIC by default. This makes queued request
-- headers (including scheduler secrets) and response bodies readable by any
-- role that can reach the net schema. It also permits untrusted roles to queue
-- outbound HTTP requests if the schema is exposed through a SQL/API path.
--
-- Keep the schema itself intact for extension compatibility, but remove all
-- client-role access to pg_net objects. Trusted server-side callers retain the
-- minimum table rights needed by net.http_*:
--   * queue: INSERT + SELECT(id) for INSERT ... RETURNING id
--   * response: SELECT for http_collect_response
--   * queue sequence: USAGE for generated request IDs
--   * functions: EXECUTE for service_role and the pg_cron postgres role
--
-- The extension owner (supabase_admin) retains owner privileges. No request is
-- sent and no queued row is read or changed by this migration.

DO $migration$
DECLARE
  v_sequence text;
BEGIN
  IF to_regnamespace('net') IS NULL THEN
    RAISE NOTICE 'pg_net schema is absent; privilege closure skipped on this database';
    RETURN;
  END IF;

  IF to_regclass('net.http_request_queue') IS NULL
     OR to_regclass('net._http_response') IS NULL THEN
    RAISE EXCEPTION 'pg_net privilege closure expected net.http_request_queue and net._http_response';
  END IF;

  -- Remove extension defaults and any direct client grants. This deliberately
  -- covers every current table, sequence, and function in net, not just the
  -- two catalog objects observed today.
  EXECUTE 'REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA net FROM PUBLIC, anon, authenticated';
  EXECUTE 'REVOKE ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA net FROM PUBLIC, anon, authenticated';
  EXECUTE 'REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA net FROM PUBLIC, anon, authenticated';

  -- pg_net request helpers are SECURITY INVOKER. Preserve their trusted server
  -- call path while preventing anon/authenticated from queueing or reading HTTP.
  EXECUTE 'GRANT INSERT ON TABLE net.http_request_queue TO service_role, postgres';
  EXECUTE 'GRANT SELECT (id) ON TABLE net.http_request_queue TO service_role, postgres';
  EXECUTE 'GRANT SELECT ON TABLE net._http_response TO service_role, postgres';

  v_sequence := pg_get_serial_sequence('net.http_request_queue', 'id');
  IF v_sequence IS NULL THEN
    RAISE EXCEPTION 'pg_net request queue id sequence could not be resolved';
  END IF;
  EXECUTE format(
    'GRANT USAGE ON SEQUENCE %s TO service_role, postgres',
    v_sequence::regclass
  );

  -- Grant trusted execution after the blanket revoke. This includes the
  -- public http_get/http_post/http_delete/http_collect_response entry points
  -- and their internal helpers; it does not grant any client-role execution.
  EXECUTE 'GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA net TO service_role, postgres';

  -- Fail closed if a later extension grant or migration reopens the client
  -- surface. Positive assertions protect the cron and Edge Function callers.
  IF has_table_privilege('anon', 'net.http_request_queue', 'SELECT')
     OR has_table_privilege('anon', 'net.http_request_queue', 'INSERT')
     OR has_table_privilege('authenticated', 'net.http_request_queue', 'SELECT')
     OR has_table_privilege('authenticated', 'net.http_request_queue', 'INSERT') THEN
    RAISE EXCEPTION 'pg_net request queue remains client-accessible';
  END IF;

  IF has_table_privilege('anon', 'net._http_response', 'SELECT')
     OR has_table_privilege('authenticated', 'net._http_response', 'SELECT') THEN
    RAISE EXCEPTION 'pg_net HTTP responses remain client-readable';
  END IF;

  IF has_function_privilege('anon', 'net.http_post(text,jsonb,jsonb,jsonb,integer)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'net.http_post(text,jsonb,jsonb,jsonb,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'pg_net http_post remains client-executable';
  END IF;

  IF NOT has_table_privilege('service_role', 'net.http_request_queue', 'INSERT')
     OR NOT has_column_privilege('service_role', 'net.http_request_queue', 'id', 'SELECT')
     OR NOT has_sequence_privilege('service_role', v_sequence, 'USAGE')
     OR NOT has_table_privilege('service_role', 'net._http_response', 'SELECT')
     OR NOT has_function_privilege('service_role', 'net.http_post(text,jsonb,jsonb,jsonb,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'pg_net trusted service_role call path is incomplete';
  END IF;

  IF NOT has_table_privilege('postgres', 'net.http_request_queue', 'INSERT')
     OR NOT has_column_privilege('postgres', 'net.http_request_queue', 'id', 'SELECT')
     OR NOT has_sequence_privilege('postgres', v_sequence, 'USAGE')
     OR NOT has_function_privilege('postgres', 'net.http_post(text,jsonb,jsonb,jsonb,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'pg_net trusted postgres/cron call path is incomplete';
  END IF;
END
$migration$;
