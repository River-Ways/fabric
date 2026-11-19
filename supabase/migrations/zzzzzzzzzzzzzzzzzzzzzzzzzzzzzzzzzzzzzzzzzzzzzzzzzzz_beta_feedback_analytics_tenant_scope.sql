-- Final tenant-ownership closure for beta feedback and analytics events.
-- This file sorts after the current 50-z migration so no later migration can
-- restore the older permissive policies or SECURITY DEFINER implementation.

-- Remove every known historical policy for these tables. PostgreSQL combines
-- permissive policies with OR. A single old policy can bypass the new scope.
DROP POLICY IF EXISTS "Beta feedback insertable" ON public.beta_feedback;
DROP POLICY IF EXISTS "Beta feedback admin only" ON public.beta_feedback;
DROP POLICY IF EXISTS "beta_feedback_insert_own_staff_business" ON public.beta_feedback;
DROP POLICY IF EXISTS "beta_feedback_select_same_business_admin" ON public.beta_feedback;

DROP POLICY IF EXISTS "Analytics events insertable" ON public.analytics_events;
DROP POLICY IF EXISTS "Analytics events admin only" ON public.analytics_events;
DROP POLICY IF EXISTS "Analytics events append" ON public.analytics_events;
DROP POLICY IF EXISTS "Analytics events view" ON public.analytics_events;
DROP POLICY IF EXISTS "Admins can view all analytics" ON public.analytics_events;
DROP POLICY IF EXISTS "Users can view own analytics" ON public.analytics_events;
DROP POLICY IF EXISTS "Users insert own analytics" ON public.analytics_events;
DROP POLICY IF EXISTS "Service can insert analytics" ON public.analytics_events;
DROP POLICY IF EXISTS "Admins can view business analytics" ON public.analytics_events;
DROP POLICY IF EXISTS "analytics_events_insert_own_staff_business" ON public.analytics_events;
DROP POLICY IF EXISTS "analytics_events_select_same_business_admin" ON public.analytics_events;

CREATE POLICY "beta_feedback_insert_own_staff_business"
  ON public.beta_feedback FOR INSERT TO authenticated
  WITH CHECK (
    business_id IS NOT NULL AND staff_id IS NOT NULL
    AND EXISTS (SELECT 1 FROM public.get_current_staff() cs
      WHERE cs.business_id = beta_feedback.business_id AND cs.id = beta_feedback.staff_id)
  );

CREATE POLICY "beta_feedback_select_same_business_admin"
  ON public.beta_feedback FOR SELECT TO authenticated
  USING (
    business_id IS NOT NULL
    AND EXISTS (SELECT 1 FROM public.get_current_staff() cs
      WHERE cs.business_id = beta_feedback.business_id AND cs.role IN ('owner', 'admin'))
  );

CREATE POLICY "analytics_events_insert_own_staff_business"
  ON public.analytics_events FOR INSERT TO authenticated
  WITH CHECK (
    business_id IS NOT NULL AND staff_id IS NOT NULL
    AND EXISTS (SELECT 1 FROM public.get_current_staff() cs
      WHERE cs.business_id = analytics_events.business_id AND cs.id = analytics_events.staff_id)
  );

CREATE POLICY "analytics_events_select_same_business_admin"
  ON public.analytics_events FOR SELECT TO authenticated
  USING (
    business_id IS NOT NULL
    AND EXISTS (SELECT 1 FROM public.get_current_staff() cs
      WHERE cs.business_id = analytics_events.business_id AND cs.role IN ('owner', 'admin'))
  );

CREATE OR REPLACE FUNCTION public.track_analytics_event(
  p_event_name TEXT, p_meta JSONB DEFAULT '{}',
  p_business_id UUID DEFAULT NULL, p_staff_id UUID DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_staff record;
BEGIN
  SELECT * INTO v_staff FROM public.get_current_staff() cs
  WHERE cs.business_id = p_business_id LIMIT 1;

  IF v_staff.id IS NULL THEN RAISE EXCEPTION 'Not authorized'; END IF;
  IF p_staff_id IS NOT NULL AND p_staff_id IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  INSERT INTO public.analytics_events (business_id, staff_id, event_name, meta)
  VALUES (v_staff.business_id, v_staff.id, p_event_name, COALESCE(p_meta, '{}'::jsonb));
END;
$$;

REVOKE ALL ON FUNCTION public.track_analytics_event(text, jsonb, uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.track_analytics_event(text, jsonb, uuid, uuid) TO authenticated, service_role;

DO $verify$
DECLARE
  v_beta_policy_count integer;
  v_analytics_policy_count integer;
BEGIN
  SELECT count(*) INTO v_beta_policy_count
  FROM pg_policy WHERE polrelid = 'public.beta_feedback'::regclass;
  SELECT count(*) INTO v_analytics_policy_count
  FROM pg_policy WHERE polrelid = 'public.analytics_events'::regclass;

  IF v_beta_policy_count <> 2 THEN
    RAISE EXCEPTION 'beta_feedback must have exactly two tenant-scoped policies; found %', v_beta_policy_count;
  END IF;
  IF v_analytics_policy_count <> 2 THEN
    RAISE EXCEPTION 'analytics_events must have exactly two tenant-scoped policies; found %', v_analytics_policy_count;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policy WHERE polrelid = 'public.beta_feedback'::regclass AND polname = 'beta_feedback_insert_own_staff_business') THEN
    RAISE EXCEPTION 'beta feedback insert policy is missing';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policy WHERE polrelid = 'public.analytics_events'::regclass AND polname = 'analytics_events_select_same_business_admin') THEN
    RAISE EXCEPTION 'analytics events select policy is missing';
  END IF;
  IF has_function_privilege('anon', 'public.track_analytics_event(text,jsonb,uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute track_analytics_event';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.track_analytics_event(text,jsonb,uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated lost the guarded analytics event RPC';
  END IF;
END;
$verify$;
