-- Harden tenant ownership for beta feedback and analytics events.
-- Client-supplied business/staff/user IDs are never trusted as proof of membership.

BEGIN;

ALTER TABLE public.beta_feedback ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.analytics_events ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Beta feedback insertable" ON public.beta_feedback;
DROP POLICY IF EXISTS "Beta feedback admin only" ON public.beta_feedback;
DROP POLICY IF EXISTS "Analytics events append" ON public.analytics_events;
DROP POLICY IF EXISTS "Analytics events view" ON public.analytics_events;
DROP POLICY IF EXISTS "Analytics events insertable" ON public.analytics_events;
DROP POLICY IF EXISTS "Analytics events admin only" ON public.analytics_events;
DROP POLICY IF EXISTS "Admins can view all analytics" ON public.analytics_events;
DROP POLICY IF EXISTS "Users can view own analytics" ON public.analytics_events;
DROP POLICY IF EXISTS "Users insert own analytics" ON public.analytics_events;

CREATE POLICY "beta_feedback_insert_own_staff_business"
  ON public.beta_feedback FOR INSERT TO authenticated
  WITH CHECK (
    business_id IS NOT NULL
    AND staff_id IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.get_current_staff() cs
      WHERE cs.business_id = beta_feedback.business_id
        AND cs.id = beta_feedback.staff_id
    )
  );

CREATE POLICY "beta_feedback_select_same_business_admin"
  ON public.beta_feedback FOR SELECT TO authenticated
  USING (
    business_id IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.get_current_staff() cs
      WHERE cs.business_id = beta_feedback.business_id
        AND cs.role IN ('owner', 'admin')
    )
  );

CREATE POLICY "analytics_events_insert_own_staff_business"
  ON public.analytics_events FOR INSERT TO authenticated
  WITH CHECK (
    business_id IS NOT NULL
    AND staff_id IS NOT NULL
    AND user_id = (SELECT auth.uid())
    AND EXISTS (
      SELECT 1
      FROM public.get_current_staff() cs
      WHERE cs.business_id = analytics_events.business_id
        AND cs.id = analytics_events.staff_id
    )
  );

CREATE POLICY "analytics_events_select_business_admin_manager"
  ON public.analytics_events FOR SELECT TO authenticated
  USING (
    business_id IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.get_current_staff() cs
      WHERE cs.business_id = analytics_events.business_id
        AND cs.role IN ('owner', 'admin', 'manager')
    )
  );

-- Preserve personal analytics while preventing a user from reading their own
-- event rows under a different business membership.
CREATE POLICY "analytics_events_select_own_staff_business"
  ON public.analytics_events FOR SELECT TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    AND business_id IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.get_current_staff() cs
      WHERE cs.business_id = analytics_events.business_id
    )
  );

CREATE OR REPLACE FUNCTION public.track_analytics_event(
  p_event_name TEXT,
  p_meta JSONB DEFAULT '{}',
  p_business_id UUID DEFAULT NULL,
  p_staff_id UUID DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public, pg_temp
AS $track$
DECLARE
  v_staff record;
BEGIN
  SELECT * INTO v_staff
  FROM public.get_current_staff() cs
  WHERE cs.business_id = p_business_id
    AND (p_staff_id IS NULL OR cs.id = p_staff_id)
  LIMIT 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  INSERT INTO public.analytics_events (business_id, staff_id, user_id, event_name, meta)
  VALUES (v_staff.business_id, v_staff.id, auth.uid(), p_event_name, COALESCE(p_meta, '{}'::jsonb));
END;
$track$;

REVOKE ALL ON FUNCTION public.track_analytics_event(text, jsonb, uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.track_analytics_event(text, jsonb, uuid, uuid) TO authenticated;

-- Canonical frontend RPC. Require the authenticated user to own the supplied
-- user ID and to belong to the supplied business. Trusted service-role callers
-- may write server-generated events on behalf of a user.
CREATE OR REPLACE FUNCTION public.record_analytics_event(
  p_business_id UUID DEFAULT NULL,
  p_user_id UUID DEFAULT NULL,
  p_event_name TEXT DEFAULT NULL,
  p_category TEXT DEFAULT NULL,
  p_page TEXT DEFAULT NULL,
  p_component TEXT DEFAULT NULL,
  p_action TEXT DEFAULT NULL,
  p_metadata JSONB DEFAULT '{}'::jsonb,
  p_duration_ms INTEGER DEFAULT NULL,
  p_session_id TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public, pg_temp
AS $record$
DECLARE
  v_event_id UUID;
  v_staff_id UUID;
BEGIN
  IF COALESCE(auth.jwt() ->> 'role', '') <> 'service_role' THEN
    IF auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid() THEN
      RAISE EXCEPTION 'Not authorized';
    END IF;

    IF p_business_id IS NULL THEN
      RAISE EXCEPTION 'Not authorized';
    END IF;

    SELECT cs.id INTO v_staff_id
    FROM public.get_current_staff() cs
    WHERE cs.business_id = p_business_id
    LIMIT 1;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Not authorized';
    END IF;
  END IF;

  INSERT INTO public.analytics_events (
    business_id, staff_id, user_id, event_name, category,
    page, component, action, metadata, duration_ms, session_id
  ) VALUES (
    p_business_id, v_staff_id, p_user_id, p_event_name, p_category,
    p_page, p_component, p_action, COALESCE(p_metadata, '{}'::jsonb),
    p_duration_ms, p_session_id
  )
  RETURNING id INTO v_event_id;

  RETURN v_event_id;
END;
$record$;

REVOKE ALL ON FUNCTION public.record_analytics_event(uuid, uuid, text, text, text, text, text, jsonb, integer, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_analytics_event(uuid, uuid, text, text, text, text, text, jsonb, integer, text) TO authenticated, service_role;

-- Legacy overloads are not part of the public RPC contract. Remove client
-- execution while retaining service-role compatibility for trusted workers.
DO $privileges$
DECLARE
  v_function record;
BEGIN
  FOR v_function IN
    SELECT p.oid::regprocedure AS signature,
           pg_get_function_identity_arguments(p.oid) AS identity_arguments
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'record_analytics_event'
  LOOP
    IF v_function.identity_arguments <> 'uuid, uuid, text, text, text, text, text, jsonb, integer, text' THEN
      EXECUTE format(
        'REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated',
        v_function.signature
      );
      EXECUTE format(
        'GRANT EXECUTE ON FUNCTION %s TO service_role',
        v_function.signature
      );
    END IF;
  END LOOP;
END;
$privileges$;

DO $verify$
BEGIN
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.beta_feedback'::regclass) THEN
    RAISE EXCEPTION 'beta_feedback row-level security is disabled';
  END IF;

  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.analytics_events'::regclass) THEN
    RAISE EXCEPTION 'analytics_events row-level security is disabled';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polrelid = 'public.beta_feedback'::regclass
      AND polname NOT IN (
        'beta_feedback_insert_own_staff_business',
        'beta_feedback_select_same_business_admin'
      )
  ) THEN
    RAISE EXCEPTION 'unexpected beta_feedback policy remains; inspect before release';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polrelid = 'public.analytics_events'::regclass
      AND polname NOT IN (
        'analytics_events_insert_own_staff_business',
        'analytics_events_select_business_admin_manager',
        'analytics_events_select_own_staff_business'
      )
  ) THEN
    RAISE EXCEPTION 'unexpected analytics_events policy remains; inspect before release';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polrelid = 'public.beta_feedback'::regclass
      AND polname = 'beta_feedback_insert_own_staff_business'
  ) THEN
    RAISE EXCEPTION 'beta feedback insert policy is missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polrelid = 'public.analytics_events'::regclass
      AND polname = 'analytics_events_select_business_admin_manager'
  ) THEN
    RAISE EXCEPTION 'analytics events admin select policy is missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polrelid = 'public.analytics_events'::regclass
      AND polname = 'analytics_events_select_own_staff_business'
  ) THEN
    RAISE EXCEPTION 'analytics events own-user select policy is missing';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polrelid = 'public.analytics_events'::regclass
      AND polname IN (
        'Analytics events append',
        'Analytics events view',
        'Analytics events insertable',
        'Analytics events admin only',
        'Admins can view all analytics',
        'Users can view own analytics',
        'Users insert own analytics'
      )
  ) THEN
    RAISE EXCEPTION 'legacy analytics policy remains active';
  END IF;

  IF (SELECT prosecdef FROM pg_proc WHERE oid = to_regprocedure('public.track_analytics_event(text,jsonb,uuid,uuid)')) THEN
    RAISE EXCEPTION 'track_analytics_event must execute as invoker';
  END IF;

  IF (SELECT prosecdef FROM pg_proc WHERE oid = to_regprocedure('public.record_analytics_event(uuid,uuid,text,text,text,text,text,jsonb,integer,text)')) THEN
    RAISE EXCEPTION 'record_analytics_event must execute as invoker';
  END IF;

  IF has_function_privilege('anon', 'public.track_analytics_event(text,jsonb,uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute track_analytics_event';
  END IF;

  IF has_function_privilege('anon', 'public.record_analytics_event(uuid,uuid,text,text,text,text,text,jsonb,integer,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute canonical record_analytics_event';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'record_analytics_event'
      AND pg_get_function_identity_arguments(p.oid) <> 'uuid, uuid, text, text, text, text, text, jsonb, integer, text'
      AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
  ) THEN
    RAISE EXCEPTION 'authenticated can execute a legacy record_analytics_event overload';
  END IF;
END;
$verify$;

COMMIT;
