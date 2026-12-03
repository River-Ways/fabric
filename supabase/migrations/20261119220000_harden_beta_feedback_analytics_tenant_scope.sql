-- Harden tenant ownership for beta feedback and analytics events.
-- Client-supplied business/staff IDs are never trusted as proof of membership.

-- Precondition: abort BEFORE any DROP if a column this file depends on is
-- missing. `analytics_events` is created with `staff_id` by 019 and without it
-- by 037/998, and both use CREATE TABLE IF NOT EXISTS, so whichever ran first
-- decides the shape. On a database that took the 037/998 shape the policy
-- statements below fail — and because the apply script runs psql without
-- --single-transaction, the DROPs above would already have committed, leaving
-- the tables with RLS enabled and no policies at all. Failing here instead
-- leaves the database untouched.
DO $precondition$
DECLARE
  missing TEXT[] := ARRAY[]::TEXT[];
  tgt     regclass;
  pairs   TEXT[][] := ARRAY[
             ['beta_feedback', 'business_id,staff_id'],
             ['analytics_events', 'business_id,staff_id']
           ];
  i       INT;
BEGIN
  FOR i IN 1 .. array_length(pairs, 1) LOOP
    tgt := to_regclass('public.' || pairs[i][1]);
    IF tgt IS NULL THEN
      missing := array_append(missing, pairs[i][1] || '(table absent)');
    ELSIF NOT (
      SELECT count(*) = array_length(string_to_array(pairs[i][2], ','), 1)
        FROM pg_attribute
       WHERE attrelid = tgt
         AND attname = ANY (string_to_array(pairs[i][2], ','))
         AND NOT attisdropped
    ) THEN
      missing := array_append(missing, pairs[i][1] || '(' || pairs[i][2] || ')');
    END IF;
  END LOOP;

  IF array_length(missing, 1) IS NOT NULL THEN
    RAISE EXCEPTION
      'refusing to apply: missing required columns on %. Repair the column shape first (see 20261008200500_shadowed_column_repair.sql).',
      array_to_string(missing, ', ');
  END IF;
END;
$precondition$;

DROP POLICY IF EXISTS "Beta feedback insertable" ON public.beta_feedback;
DROP POLICY IF EXISTS "Beta feedback admin only" ON public.beta_feedback;
DROP POLICY IF EXISTS "Analytics events insertable" ON public.analytics_events;
DROP POLICY IF EXISTS "Analytics events admin only" ON public.analytics_events;

-- Drop the new names too, so a retry after a partial failure can complete
-- rather than aborting on "policy already exists" and leaving a half-applied set.
DROP POLICY IF EXISTS "beta_feedback_insert_own_staff_business" ON public.beta_feedback;
DROP POLICY IF EXISTS "beta_feedback_select_same_business_admin" ON public.beta_feedback;
DROP POLICY IF EXISTS "analytics_events_insert_own_staff_business" ON public.analytics_events;
DROP POLICY IF EXISTS "analytics_events_select_same_business_admin" ON public.analytics_events;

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
    AND EXISTS (
      SELECT 1
      FROM public.get_current_staff() cs
      WHERE cs.business_id = analytics_events.business_id
        AND cs.id = analytics_events.staff_id
    )
  );

CREATE POLICY "analytics_events_select_same_business_admin"
  ON public.analytics_events FOR SELECT TO authenticated
  USING (
    business_id IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.get_current_staff() cs
      WHERE cs.business_id = analytics_events.business_id
        AND cs.role IN ('owner', 'admin')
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
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_staff record;
BEGIN
  SELECT * INTO v_staff
  FROM public.get_current_staff() cs
  WHERE cs.business_id = p_business_id
  LIMIT 1;

  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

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
BEGIN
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
      AND polname = 'analytics_events_select_same_business_admin'
  ) THEN
    RAISE EXCEPTION 'analytics events select policy is missing';
  END IF;
  IF has_function_privilege('anon', 'public.track_analytics_event(text,jsonb,uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute track_analytics_event';
  END IF;
END;
$verify$;
