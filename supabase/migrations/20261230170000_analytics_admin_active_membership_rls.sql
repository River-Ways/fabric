-- The legacy 037 policy checked owner/admin role but ignored the
-- canonical active flags. Keep analytics reads tied to an active membership.
DROP POLICY IF EXISTS "Admins can view all analytics" ON public.analytics_events;
DROP POLICY IF EXISTS "Active admins can view all analytics" ON public.analytics_events;
DROP POLICY IF EXISTS "Admins can view business analytics" ON public.analytics_events;

CREATE POLICY "Active admins can view all analytics"
ON public.analytics_events
FOR SELECT TO authenticated
USING (
  business_id IN (
    SELECT s.business_id
    FROM public.staff s
    WHERE s.user_id = (select auth.uid())
      AND s.role IN ('owner', 'admin')
      AND COALESCE(s.is_active, true)
      AND COALESCE(s.active, true)
  )
);

-- Own-event visibility is also limited to an active staff identity. A valid
-- but deactivated Supabase session must not retain direct analytics access.
DROP POLICY IF EXISTS "Users can view own analytics" ON public.analytics_events;
DROP POLICY IF EXISTS "Active users can view own analytics" ON public.analytics_events;

CREATE POLICY "Active users can view own analytics"
ON public.analytics_events
FOR SELECT TO authenticated
USING (
  user_id = (select auth.uid())
  AND business_id IN (
    SELECT s.business_id
    FROM public.staff s
    WHERE s.user_id = (select auth.uid())
      AND COALESCE(s.is_active, true)
      AND COALESCE(s.active, true)
  )
);
