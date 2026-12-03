-- Rollback for 20261203130000_analytics_write_authorization.sql (Batch 1b).
--
-- Restores the exact pre-1b state, including the cross-tenant-permissive
-- `analytics_events_insert_own` policy. Use only if 1b must be reverted; the
-- state this restores is the one 1b exists to close.
--
-- Apply with --single-transaction:
--   psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 --single-transaction -f <this file>

DROP POLICY IF EXISTS "Analytics events append"     ON public.analytics_events;
DROP POLICY IF EXISTS "analytics_events_insert_own" ON public.analytics_events;

-- Original expressions, read from pg_policies before 1b was applied.
CREATE POLICY "Analytics events append" ON public.analytics_events FOR INSERT TO public
  WITH CHECK (
    business_id IN (SELECT get_current_staff.business_id FROM get_current_staff())
  );

CREATE POLICY "analytics_events_insert_own" ON public.analytics_events FOR INSERT TO authenticated
  WITH CHECK ((SELECT auth.uid()) = user_id);

GRANT INSERT, UPDATE, DELETE ON public.analytics_events TO authenticated;

DO $restore$
BEGIN
  IF to_regprocedure('public.track_event(text,text,jsonb,text,text)') IS NOT NULL THEN
    GRANT EXECUTE ON FUNCTION public.track_event(text,text,jsonb,text,text) TO authenticated;
  END IF;
END;
$restore$;

DO $verify$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policy
     WHERE polrelid = 'public.analytics_events'::regclass AND polname = 'analytics_events_insert_own'
  ) THEN
    RAISE EXCEPTION 'rollback did not restore analytics_events_insert_own';
  END IF;
  IF NOT has_table_privilege('authenticated', 'public.analytics_events', 'INSERT') THEN
    RAISE EXCEPTION 'rollback did not restore INSERT for authenticated';
  END IF;
END;
$verify$;
