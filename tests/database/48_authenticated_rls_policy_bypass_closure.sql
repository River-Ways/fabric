-- Authenticated-user cross-tenant write-policy closure.
--
-- This is a catalog-only regression gate for broad INSERT/UPDATE policies that
-- can bypass business-scoped RPCs or let a member mutate another tenant's
-- default records. It intentionally performs no application-data writes.
--
-- A failing result means the source migration chain still contains an
-- authenticated direct-write path that must be closed by a forward migration.

BEGIN;

DO $closure$
DECLARE
  v_failures text[] := ARRAY[]::text[];
  v_policy record;
BEGIN
  -- Event registrations must be created through register_for_event(), which
  -- validates event state, capacity, deadline, and waitlist behavior.
  IF has_table_privilege('anon', 'public.event_registrations', 'INSERT')
     OR has_table_privilege('authenticated', 'public.event_registrations', 'INSERT') THEN
    v_failures := array_append(v_failures, 'event_registrations still grants direct client INSERT');
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='event_registrations' AND cmd IN ('INSERT','ALL')
      AND replace(replace(lower(btrim(coalesce(with_check,''))),'(',''),')','')='true'
  ) THEN
    v_failures := array_append(v_failures, 'event_registrations retains an unconditional INSERT policy');
  END IF;

  -- Portal comments are written by the verified portal-session/server path;
  -- authenticated users must not forge internal notes against arbitrary tickets.
  IF has_table_privilege('anon', 'public.portal_comments', 'INSERT')
     OR has_table_privilege('authenticated', 'public.portal_comments', 'INSERT') THEN
    v_failures := array_append(v_failures, 'portal_comments still grants direct client INSERT');
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='portal_comments' AND cmd IN ('INSERT','ALL')
      AND replace(replace(lower(btrim(coalesce(with_check,''))),'(',''),')','')='true'
  ) THEN
    v_failures := array_append(v_failures, 'portal_comments retains an unconditional INSERT policy');
  END IF;

  -- Subscription confirmation and unsubscribe tokens are server-owned fields.
  IF has_table_privilege('anon', 'public.status_page_subscribers', 'INSERT')
     OR has_table_privilege('authenticated', 'public.status_page_subscribers', 'INSERT') THEN
    v_failures := array_append(v_failures, 'status_page_subscribers still grants direct client INSERT');
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='status_page_subscribers' AND cmd IN ('INSERT','ALL')
      AND replace(replace(lower(btrim(coalesce(with_check,''))),'(',''),')','')='true'
  ) THEN
    v_failures := array_append(v_failures, 'status_page_subscribers retains an unconditional INSERT policy');
  END IF;

  -- Default knowledge spaces are per-business, not global writable templates.
  FOR v_policy IN
    SELECT policyname, qual, with_check
    FROM pg_policies
    WHERE schemaname='public' AND tablename='kb_spaces' AND cmd IN ('UPDATE','ALL')
      AND (coalesce(qual,'') ILIKE '%is_default%' OR coalesce(with_check,'') ILIKE '%is_default%')
  LOOP
    IF coalesce(v_policy.qual,'') NOT ILIKE '%business_id%'
       OR coalesce(v_policy.qual,'') NOT ILIKE '%get_current_staff%'
       OR coalesce(v_policy.with_check,'') NOT ILIKE '%business_id%'
       OR coalesce(v_policy.with_check,'') NOT ILIKE '%get_current_staff%' THEN
      v_failures := array_append(v_failures, 'kb_spaces default UPDATE policy is not business-scoped in USING and WITH CHECK');
    END IF;
  END LOOP;

  -- The old user_id-only policy is OR-combined with the scoped policy and
  -- therefore defeats its business/staff predicates.
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='analytics_events'
      AND policyname IN ('analytics_events_insert_own', 'Analytics events append')
  ) THEN
    v_failures := array_append(v_failures, 'analytics_events legacy INSERT policy bypass remains');
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='analytics_events'
      AND policyname='Analytics events admin only'
  ) THEN
    v_failures := array_append(v_failures, 'analytics_events broad business_id-null SELECT policy remains');
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='beta_feedback'
      AND policyname='Beta feedback admin only'
  ) THEN
    v_failures := array_append(v_failures, 'beta_feedback broad business_id-null SELECT policy remains');
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='beta_feedback'
      AND policyname='beta_feedback_select_same_business_admin'
  ) THEN
    v_failures := array_append(v_failures, 'beta_feedback lacks same-business admin SELECT policy');
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='analytics_events' AND cmd='INSERT'
      AND coalesce(with_check,'') ILIKE '%business_id%'
      AND coalesce(with_check,'') ILIKE '%staff_id%'
      AND coalesce(with_check,'') ILIKE '%get_current_staff%'
  ) THEN
    v_failures := array_append(v_failures, 'analytics_events lacks a business+staff-scoped INSERT policy');
  END IF;

  -- Export rows are server-created after role/scope checks; the old user_id
  -- policy lets a caller forge metadata for another business.
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='data_exports'
      AND policyname='Users can create exports'
  ) THEN
    v_failures := array_append(v_failures, 'data_exports legacy user_id-only INSERT policy remains');
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='data_exports' AND cmd='INSERT'
      AND coalesce(with_check,'') ILIKE '%can_export_scoped_data%'
  ) THEN
    v_failures := array_append(v_failures, 'data_exports lacks the scoped export authorization policy');
  END IF;

  IF cardinality(v_failures) > 0 THEN
    RAISE EXCEPTION 'FAIL: authenticated RLS policy bypasses remain: %', array_to_string(v_failures, '; ');
  END IF;

  RAISE NOTICE 'PASS: authenticated direct-write paths are business-scoped or server-mediated';
END;
$closure$;

ROLLBACK;
