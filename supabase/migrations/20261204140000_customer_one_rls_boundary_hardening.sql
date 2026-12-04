-- Customer One: close direct-table authorization bypasses and make timesheet
-- submission a single server-authorized transition.
--
-- This migration is additive and idempotent. It corrects production policy drift
-- that was not represented in the deployed migration history. It does not
-- rewrite customer rows or alter existing business data.

BEGIN;

-- Portal session bearer tokens must never be directly readable by workspace
-- users. Portal access is mediated by the narrowly-scoped token RPCs.
DO $$
DECLARE p record;
BEGIN
  FOR p IN SELECT policyname FROM pg_policies
           WHERE schemaname='public' AND tablename='portal_sessions'
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.portal_sessions', p.policyname);
  END LOOP;
END $$;
REVOKE ALL ON TABLE public.portal_sessions FROM anon, authenticated;

-- Anonymous callers must not hold direct table grants on private business or XP data.
-- RLS policies already scope authenticated access; the anon role has no valid
-- business membership or auth.uid(), so these grants only widen the attack surface.
REVOKE ALL ON TABLE public.businesses, public.user_xp FROM anon;

-- Alert history is read-only to workspace users. Acknowledge/resolve actions
-- use the authorized SECURITY DEFINER RPC, not direct table mutation.
DO $$
DECLARE p record;
BEGIN
  FOR p IN SELECT policyname FROM pg_policies
           WHERE schemaname='public' AND tablename='alert_history'
             AND cmd <> 'SELECT'
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.alert_history', p.policyname);
  END LOOP;
END $$;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.alert_history FROM anon, authenticated;
DROP POLICY IF EXISTS "Alert history view" ON public.alert_history;
CREATE POLICY alert_history_select_business
  ON public.alert_history FOR SELECT TO authenticated
  USING (
    rule_id IN (
      SELECT ar.id FROM public.alert_rules ar
      WHERE ar.business_id = (SELECT business_id FROM public.get_current_staff() LIMIT 1)
    )
  );

-- Announcements are visible within a business, but only owner/admin/manager
-- may create, edit or delete them. PostgreSQL permissive policies are ORed;
-- remove the former broad ALL policy that bypassed the manager policies.
DO $$
DECLARE p record;
BEGIN
  FOR p IN SELECT policyname FROM pg_policies
           WHERE schemaname='public' AND tablename='announcements'
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.announcements', p.policyname);
  END LOOP;
END $$;
CREATE POLICY announcements_select_business
  ON public.announcements FOR SELECT TO authenticated
  USING (business_id = (SELECT business_id FROM public.get_current_staff() LIMIT 1));
CREATE POLICY announcements_insert_managers
  ON public.announcements FOR INSERT TO authenticated
  WITH CHECK (
    business_id = (SELECT business_id FROM public.get_current_staff() WHERE role IN ('owner','admin','manager') LIMIT 1)
  );
CREATE POLICY announcements_update_managers
  ON public.announcements FOR UPDATE TO authenticated
  USING (
    business_id = (SELECT business_id FROM public.get_current_staff() WHERE role IN ('owner','admin','manager') LIMIT 1)
  )
  WITH CHECK (
    business_id = (SELECT business_id FROM public.get_current_staff() WHERE role IN ('owner','admin','manager') LIMIT 1)
  );
CREATE POLICY announcements_delete_managers
  ON public.announcements FOR DELETE TO authenticated
  USING (
    business_id = (SELECT business_id FROM public.get_current_staff() WHERE role IN ('owner','admin','manager') LIMIT 1)
  );

-- Leave requests can contain medical/personal explanations and attachments.
-- Employees may see/create their own requests; only managers may see or
-- administer requests for the wider business. Employees cannot self-approve.
DO $$
DECLARE p record;
BEGIN
  FOR p IN SELECT policyname FROM pg_policies
           WHERE schemaname='public' AND tablename='leave_requests'
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.leave_requests', p.policyname);
  END LOOP;
END $$;
CREATE POLICY leave_requests_select_self
  ON public.leave_requests FOR SELECT TO authenticated
  USING (
    staff_id = (SELECT id FROM public.get_current_staff() LIMIT 1)
    AND business_id = (SELECT business_id FROM public.get_current_staff() LIMIT 1)
  );
CREATE POLICY leave_requests_select_managers
  ON public.leave_requests FOR SELECT TO authenticated
  USING (
    business_id = (SELECT business_id FROM public.get_current_staff() WHERE role IN ('owner','admin','manager') LIMIT 1)
  );
CREATE POLICY leave_requests_insert_self
  ON public.leave_requests FOR INSERT TO authenticated
  WITH CHECK (
    staff_id = (SELECT id FROM public.get_current_staff() LIMIT 1)
    AND business_id = (SELECT business_id FROM public.get_current_staff() LIMIT 1)
  );
CREATE POLICY leave_requests_manager_all
  ON public.leave_requests FOR ALL TO authenticated
  USING (
    business_id = (SELECT business_id FROM public.get_current_staff() WHERE role IN ('owner','admin','manager') LIMIT 1)
  )
  WITH CHECK (
    business_id = (SELECT business_id FROM public.get_current_staff() WHERE role IN ('owner','admin','manager') LIMIT 1)
  );

-- Time-off requests are written only through request_time_off / approve_time_off
-- RPCs, which derive the actor and business from auth.uid(). Remove direct
-- INSERT/UPDATE/DELETE grants and keep scoped read access.
DO $$
DECLARE p record;
BEGIN
  FOR p IN SELECT policyname FROM pg_policies
           WHERE schemaname='public' AND tablename='time_off_requests'
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.time_off_requests', p.policyname);
  END LOOP;
END $$;
CREATE POLICY time_off_requests_select_self
  ON public.time_off_requests FOR SELECT TO authenticated
  USING (
    staff_id = (SELECT id FROM public.get_current_staff() LIMIT 1)
    AND business_id = (SELECT business_id FROM public.get_current_staff() LIMIT 1)
  );
CREATE POLICY time_off_requests_select_managers
  ON public.time_off_requests FOR SELECT TO authenticated
  USING (
    business_id = (SELECT business_id FROM public.get_current_staff() WHERE role IN ('owner','admin','manager') LIMIT 1)
  );
REVOKE INSERT, UPDATE, DELETE ON TABLE public.time_off_requests FROM anon, authenticated;

-- Timesheets are private to the employee and management. All state transitions
-- occur through create_draft_timesheet, submit_timesheet and decide_timesheet.
DO $$
DECLARE p record;
BEGIN
  FOR p IN SELECT policyname FROM pg_policies
           WHERE schemaname='public' AND tablename='timesheets'
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.timesheets', p.policyname);
  END LOOP;
END $$;
CREATE POLICY timesheets_select_self
  ON public.timesheets FOR SELECT TO authenticated
  USING (
    staff_id = (SELECT id FROM public.get_current_staff() LIMIT 1)
    AND business_id = (SELECT business_id FROM public.get_current_staff() LIMIT 1)
  );
CREATE POLICY timesheets_select_managers
  ON public.timesheets FOR SELECT TO authenticated
  USING (
    business_id = (SELECT business_id FROM public.get_current_staff() WHERE role IN ('owner','admin','manager') LIMIT 1)
  );
REVOKE INSERT, UPDATE, DELETE ON TABLE public.timesheets FROM anon, authenticated;
GRANT SELECT ON TABLE public.timesheets TO authenticated;

CREATE OR REPLACE FUNCTION public.create_draft_timesheet(
  p_week_start date,
  p_week_end date
)
RETURNS TABLE(id uuid, status text, total_minutes integer, billable_minutes integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_timesheet public.timesheets%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_staff
  FROM public.staff
  WHERE user_id=auth.uid() AND COALESCE(is_active,active,true)
  LIMIT 1;
  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  IF p_week_start IS NULL OR p_week_end IS NULL OR p_week_end <> p_week_start + 6 THEN
    RAISE EXCEPTION 'Invalid timesheet week' USING ERRCODE='22023';
  END IF;

  INSERT INTO public.timesheets(business_id,staff_id,week_start,week_end,status)
  VALUES(v_staff.business_id,v_staff.id,p_week_start,p_week_end,'draft')
  ON CONFLICT (staff_id,week_start) DO NOTHING;

  SELECT * INTO v_timesheet
  FROM public.timesheets
  WHERE staff_id=v_staff.id AND week_start=p_week_start
  FOR UPDATE;

  IF v_timesheet.id IS NULL
     OR v_timesheet.business_id IS DISTINCT FROM v_staff.business_id
     OR v_timesheet.week_end IS DISTINCT FROM p_week_end THEN
    RAISE EXCEPTION 'Timesheet not found for this workspace' USING ERRCODE='42501';
  END IF;

  IF v_timesheet.status NOT IN ('draft','reopened') THEN
    RAISE EXCEPTION 'Timesheet is not editable' USING ERRCODE='42501';
  END IF;

  RETURN QUERY
  SELECT v_timesheet.id,v_timesheet.status,v_timesheet.total_minutes,v_timesheet.billable_minutes;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_draft_timesheet(date,date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_draft_timesheet(date,date) TO authenticated;

-- Attach the caller's own in-range entries inside the trusted transaction.
-- The browser no longer needs direct UPDATE rights on time_entries or timesheets.
CREATE OR REPLACE FUNCTION public.submit_timesheet(
  p_timesheet_id uuid,
  p_submitter_id uuid
)
RETURNS TABLE(id uuid, status text, approval_id uuid)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_timesheet public.timesheets%ROWTYPE;
  v_staff public.staff%ROWTYPE;
  v_approval_id uuid;
BEGIN
  IF auth.uid() IS NULL OR p_submitter_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_staff
  FROM public.staff
  WHERE user_id=auth.uid() AND COALESCE(is_active,active,true)
  LIMIT 1;
  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_timesheet
  FROM public.timesheets
  WHERE id=p_timesheet_id
  FOR UPDATE;

  IF NOT FOUND
     OR v_timesheet.business_id IS DISTINCT FROM v_staff.business_id
     OR v_timesheet.staff_id IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  IF v_timesheet.status NOT IN ('draft','reopened') THEN
    RAISE EXCEPTION 'Timesheet is not in a submittable state' USING ERRCODE='42501';
  END IF;

  UPDATE public.time_entries
  SET timesheet_id=p_timesheet_id
  WHERE staff_id=v_staff.id
    AND business_id=v_staff.business_id
    AND date BETWEEN v_timesheet.week_start AND v_timesheet.week_end
    AND (timesheet_id IS NULL OR timesheet_id=p_timesheet_id)
    AND COALESCE(status,'stopped') <> 'discarded';

  PERFORM public.recompute_timesheet_totals(p_timesheet_id);

  INSERT INTO public.approvals(
    business_id,entity_type,entity_id,requester_id,current_step,total_steps,status,description
  )
  VALUES(
    v_timesheet.business_id,'timesheet',v_timesheet.id,v_staff.id,1,1,'pending',
    'Timesheet '||v_timesheet.week_start||' to '||v_timesheet.week_end
  )
  RETURNING id INTO v_approval_id;

  UPDATE public.timesheets
  SET status='submitted',
      submitted_at=now(),
      approval_id=v_approval_id,
      approved_by=NULL,
      approved_at=NULL,
      rejection_reason=NULL,
      updated_at=now()
  WHERE id=p_timesheet_id;

  UPDATE public.time_entries
  SET status='stopped'
  WHERE timesheet_id=p_timesheet_id
    AND staff_id=v_staff.id
    AND business_id=v_staff.business_id
    AND status='active';

  RETURN QUERY
  SELECT t.id,t.status,t.approval_id
  FROM public.timesheets t
  WHERE t.id=p_timesheet_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.submit_timesheet(uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_timesheet(uuid,uuid) TO authenticated;

-- Time entries are private to their owner, with management access inside the
-- same business. Self-edits stop once the entry is attached to a submitted or
-- approved timesheet. Managers retain business-scoped administration.
DO $$
DECLARE p record;
BEGIN
  FOR p IN SELECT policyname FROM pg_policies
           WHERE schemaname='public' AND tablename='time_entries'
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.time_entries', p.policyname);
  END LOOP;
END $$;
CREATE POLICY time_entries_select_self
  ON public.time_entries FOR SELECT TO authenticated
  USING (
    staff_id = (SELECT id FROM public.get_current_staff() LIMIT 1)
    AND business_id = (SELECT business_id FROM public.get_current_staff() LIMIT 1)
  );
CREATE POLICY time_entries_select_managers
  ON public.time_entries FOR SELECT TO authenticated
  USING (
    business_id = (SELECT business_id FROM public.get_current_staff() WHERE role IN ('owner','admin','manager') LIMIT 1)
  );
CREATE POLICY time_entries_insert_self
  ON public.time_entries FOR INSERT TO authenticated
  WITH CHECK (
    staff_id = (SELECT id FROM public.get_current_staff() LIMIT 1)
    AND business_id = (SELECT business_id FROM public.get_current_staff() LIMIT 1)
  );
CREATE POLICY time_entries_update_self_draft
  ON public.time_entries FOR UPDATE TO authenticated
  USING (
    staff_id = (SELECT id FROM public.get_current_staff() LIMIT 1)
    AND business_id = (SELECT business_id FROM public.get_current_staff() LIMIT 1)
    AND (
      timesheet_id IS NULL OR EXISTS (
        SELECT 1 FROM public.timesheets ts
        WHERE ts.id=time_entries.timesheet_id
          AND ts.staff_id=time_entries.staff_id
          AND ts.business_id=time_entries.business_id
          AND ts.status IN ('draft','reopened')
      )
    )
  )
  WITH CHECK (
    staff_id = (SELECT id FROM public.get_current_staff() LIMIT 1)
    AND business_id = (SELECT business_id FROM public.get_current_staff() LIMIT 1)
    AND (
      timesheet_id IS NULL OR EXISTS (
        SELECT 1 FROM public.timesheets ts
        WHERE ts.id=time_entries.timesheet_id
          AND ts.staff_id=time_entries.staff_id
          AND ts.business_id=time_entries.business_id
          AND ts.status IN ('draft','reopened')
      )
    )
  );
CREATE POLICY time_entries_manager_all
  ON public.time_entries FOR ALL TO authenticated
  USING (
    business_id = (SELECT business_id FROM public.get_current_staff() WHERE role IN ('owner','admin','manager') LIMIT 1)
    AND EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id=time_entries.staff_id AND s.business_id=time_entries.business_id
    )
  )
  WITH CHECK (
    business_id = (SELECT business_id FROM public.get_current_staff() WHERE role IN ('owner','admin','manager') LIMIT 1)
    AND EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id=time_entries.staff_id AND s.business_id=time_entries.business_id
    )
  );

-- Legacy leave_requests is no longer written by the current UI, but keep its
-- employee-create path tenant-bound and prevent self-approval.
-- (Policies were recreated above; manager operations remain scoped.)

COMMIT;
