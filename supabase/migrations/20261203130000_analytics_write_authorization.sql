-- Batch 1b: analytics write authorization.
--
-- Model: exactly one writer. `record_analytics_event` (10-arg) is SECURITY
-- DEFINER, owned by postgres, derives the caller's identity server-side and
-- derives the business from the caller's staff row. Clients never write to the
-- table directly.
--
-- Evidence this closes:
--   * `analytics_events_insert_own` checked only `auth.uid() = user_id`, so any
--     authenticated user could insert a row tagged with ANY business_id.
--     Verified on production: a cross-tenant direct INSERT succeeded.
--   * `Analytics events append` is the second permissive INSERT policy; the two
--     OR together, so neither restricts the other.
--   * `track_event` is executable by authenticated and inserts `staff_id`,
--     which does not exist on the table, so every call raises.
--   * `track_analytics_event` is a second writer with no callers.
--
-- No column is added. `staff_id` is not required by any writer or reader.
--
-- Apply with --single-transaction:
--   psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 --single-transaction -f <this file>

-- 1. Obsolete client write policies. One of them is cross-tenant permissive.
DROP POLICY IF EXISTS "Analytics events append"     ON public.analytics_events;
DROP POLICY IF EXISTS "analytics_events_insert_own" ON public.analytics_events;

-- 2. Remove client write privileges. Reads are untouched.
REVOKE INSERT, UPDATE, DELETE ON public.analytics_events FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.analytics_events FROM anon;
REVOKE INSERT, UPDATE, DELETE ON public.analytics_events FROM PUBLIC;

-- 3. Establish the writer grants explicitly rather than inheriting them.
--    A newly created function grants EXECUTE to PUBLIC by default, so the
--    intended set must be stated, not assumed.
DO $grants$
BEGIN
  -- canonical writer: users and the service role only, never PUBLIC/anon
  REVOKE EXECUTE ON FUNCTION public.record_analytics_event(uuid,uuid,text,text,text,text,text,jsonb,integer,text)
    FROM PUBLIC, anon;
  GRANT EXECUTE ON FUNCTION public.record_analytics_event(uuid,uuid,text,text,text,text,text,jsonb,integer,text)
    TO authenticated, service_role;

  -- legacy five-argument overload: service role only (its callers now use the
  -- canonical signature)
  REVOKE EXECUTE ON FUNCTION public.record_analytics_event(uuid,uuid,text,text,jsonb)
    FROM PUBLIC, anon, authenticated;

  -- duplicate writers: no client surface. `track_event` cannot succeed against
  -- this table's shape, and neither has a caller.
  IF to_regprocedure('public.track_analytics_event(text,jsonb,uuid,uuid)') IS NOT NULL THEN
    REVOKE EXECUTE ON FUNCTION public.track_analytics_event(text,jsonb,uuid,uuid)
      FROM PUBLIC, anon, authenticated;
  END IF;
  IF to_regprocedure('public.track_event(text,text,jsonb,text,text)') IS NOT NULL THEN
    REVOKE EXECUTE ON FUNCTION public.track_event(text,text,jsonb,text,text)
      FROM PUBLIC, anon, authenticated;
  END IF;
END;
$grants$;

-- 4. The canonical writer must survive every change above.
DO $verify$
DECLARE
  n int;
  canonical constant text := 'public.record_analytics_event(uuid,uuid,text,text,text,text,text,jsonb,integer,text)';
BEGIN
  SELECT count(*) INTO n
    FROM pg_policy
   WHERE polrelid = 'public.analytics_events'::regclass AND polcmd = 'a';
  IF n > 0 THEN
    RAISE EXCEPTION 'an INSERT policy still exists on analytics_events';
  END IF;

  IF has_table_privilege('authenticated', 'public.analytics_events', 'INSERT') THEN
    RAISE EXCEPTION 'authenticated can still INSERT into analytics_events';
  END IF;
  IF has_table_privilege('authenticated', 'public.analytics_events', 'UPDATE') THEN
    RAISE EXCEPTION 'authenticated can still UPDATE analytics_events';
  END IF;
  IF has_table_privilege('authenticated', 'public.analytics_events', 'DELETE') THEN
    RAISE EXCEPTION 'authenticated can still DELETE from analytics_events';
  END IF;
  IF NOT has_table_privilege('authenticated', 'public.analytics_events', 'SELECT') THEN
    RAISE EXCEPTION 'authenticated lost SELECT on analytics_events';
  END IF;
  IF has_table_privilege('anon', 'public.analytics_events', 'INSERT') THEN
    RAISE EXCEPTION 'anon can INSERT into analytics_events';
  END IF;

  IF to_regprocedure(canonical) IS NULL THEN
    RAISE EXCEPTION 'the canonical ten-argument writer is missing';
  END IF;
  IF NOT has_function_privilege('authenticated', canonical, 'EXECUTE') THEN
    RAISE EXCEPTION 'the canonical writer is not executable by authenticated';
  END IF;

  IF to_regprocedure('public.track_event(text,text,jsonb,text,text)') IS NOT NULL
     AND has_function_privilege('authenticated','public.track_event(text,text,jsonb,text,text)','EXECUTE') THEN
    RAISE EXCEPTION 'track_event is still executable by authenticated';
  END IF;
  IF to_regprocedure('public.track_analytics_event(text,jsonb,uuid,uuid)') IS NOT NULL
     AND has_function_privilege('authenticated','public.track_analytics_event(text,jsonb,uuid,uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'track_analytics_event is still executable by authenticated';
  END IF;
END;
$verify$;
