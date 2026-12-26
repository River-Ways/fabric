-- Every public view exposed to browser roles must evaluate with the
-- invoker's privileges so underlying table RLS remains effective. A
-- security_barrier is not a substitute for security_invoker.
--
-- This assertion catches both known view classes (the CRM intelligence
-- projections and the compatibility/maintenance views) and any newly added
-- public view accidentally granted to anon/authenticated without invoker
-- semantics. It is intentionally fail-closed.
DO $verify$
DECLARE
  v_unsafe text;
  v_missing text;
BEGIN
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
