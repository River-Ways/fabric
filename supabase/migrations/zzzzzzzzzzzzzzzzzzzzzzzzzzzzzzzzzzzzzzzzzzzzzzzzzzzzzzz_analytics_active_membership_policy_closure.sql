-- Reapply the analytics membership policy closure after the legacy 998
-- migration. Timestamped 2026 migrations sort before 998_create_all_missing_tables.sql
-- in this repository's canonical filename order, so the earlier 20261230
-- replacement alone cannot remove policies that 998 recreates.
BEGIN;

DROP POLICY IF EXISTS "Admins can view all analytics" ON public.analytics_events;
DROP POLICY IF EXISTS "Admins can view business analytics" ON public.analytics_events;
DROP POLICY IF EXISTS "Users can view own analytics" ON public.analytics_events;
DROP POLICY IF EXISTS "Active admins can view all analytics" ON public.analytics_events;
DROP POLICY IF EXISTS "Active users can view own analytics" ON public.analytics_events;

CREATE POLICY "Active admins can view all analytics"
ON public.analytics_events
FOR SELECT TO authenticated
USING (
  business_id IN (
    SELECT s.business_id
    FROM public.staff s
    WHERE s.user_id = (SELECT auth.uid())
      AND s.role IN ('owner', 'admin')
      AND COALESCE(s.is_active, true)
      AND COALESCE(s.active, true)
  )
);

-- Do not let a deactivated member retain direct visibility through the
-- historical own-event policy. Active managers retain the separate 019
-- "Analytics events view" path through fail-closed get_current_staff().
CREATE POLICY "Active users can view own analytics"
ON public.analytics_events
FOR SELECT TO authenticated
USING (
  user_id = (SELECT auth.uid())
  AND business_id IN (
    SELECT s.business_id
    FROM public.staff s
    WHERE s.user_id = (SELECT auth.uid())
      AND COALESCE(s.is_active, true)
      AND COALESCE(s.active, true)
  )
);

DO $verify$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_policy
    WHERE polrelid = 'public.analytics_events'::regclass
      AND polname IN (
        'Admins can view all analytics',
        'Admins can view business analytics',
        'Users can view own analytics'
      )
  ) THEN
    RAISE EXCEPTION 'legacy permissive analytics SELECT policy survived the post-998 closure';
  END IF;
END
$verify$;

COMMIT;
