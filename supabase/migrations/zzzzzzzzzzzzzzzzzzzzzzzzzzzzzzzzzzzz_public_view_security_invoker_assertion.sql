-- Final migration-chain assertion: every public view exposed to browser
-- roles must evaluate with the invoker's privileges so underlying table RLS
-- remains effective. A security_barrier is not a substitute for
-- security_invoker.
--
-- This file intentionally sorts after all existing zzz* closure migrations,
-- including the unified_maintenance repair. It validates the effective final
-- chain rather than a partially constructed schema.
DO $verify$
DECLARE
  v_unsafe_tables text;
  v_truncate_grants text;
  v_unsafe text;
  v_missing text;
BEGIN
  SELECT string_agg(c.relname, ', ' ORDER BY c.relname)
    INTO v_unsafe_tables
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public'
     AND c.relkind IN ('r', 'p')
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
    INTO v_truncate_grants
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public'
     AND c.relkind IN ('r', 'p')
     AND (
       has_table_privilege('anon', c.oid, 'TRUNCATE')
       OR has_table_privilege('authenticated', c.oid, 'TRUNCATE')
     );

  IF v_truncate_grants IS NOT NULL THEN
    RAISE EXCEPTION
      'Browser roles must never have TRUNCATE on public tables: %',
      v_truncate_grants;
  END IF;

  SELECT string_agg(c.relname, ', ' ORDER BY c.relname)
    INTO v_unsafe
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public'
     AND c.relkind = 'v'
     AND (
       has_table_privilege('anon', c.oid, 'SELECT')
       OR has_table_privilege('authenticated', c.oid, 'SELECT')
     )
     AND NOT COALESCE(c.reloptions, ARRAY[]::text[]) @> ARRAY['security_invoker=true'];

  IF v_unsafe IS NOT NULL THEN
    RAISE EXCEPTION
      'Public views exposed to client roles must set security_invoker=true: %',
      v_unsafe;
  END IF;

  SELECT string_agg(required.view_name, ', ' ORDER BY required.view_name)
    INTO v_missing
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
        AND COALESCE(c.reloptions, ARRAY[]::text[]) @> ARRAY['security_invoker=true']
   );

  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION
      'Canonical public views missing or not configured with security_invoker=true: %',
      v_missing;
  END IF;
END
$verify$;
