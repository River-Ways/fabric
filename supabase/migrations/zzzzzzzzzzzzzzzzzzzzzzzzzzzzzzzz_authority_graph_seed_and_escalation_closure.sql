-- Authority graph: seed it, and stop ordinary members writing it.
--
-- TWO PRE-EXISTING DEFECTS, both reproduced on a fresh chain and on production.
--
-- (1) authority_graph is NEVER POPULATED.
--     064 creates the table and can_approve reads it; route_work reads it; the
--     only INSERT anywhere is inside the staff-offboarding transfer. Nothing
--     seeds it when a business is created or when an owner/admin is added, and
--     no client can write it. Measured after the canonical onboarding RPC
--     create_business_and_owner: authority_graph rows = 0.
--
--     Consequence: can_approve always falls through to
--     'no matching authority', so enforce_approval blocks EVERY transition into
--     'approved'. submit_timesheet succeeds (it writes the approvals row), then
--     decide_timesheet raises:
--
--       ERROR: Approval blocked: no matching authority
--       CONTEXT: ... enforce_approval_on_status_change() ... decide_timesheet()
--
--     i.e. a timesheet can be submitted and never approved, by anyone. The same
--     gate sits on every other entity type routed through approvals. Production
--     carries 38 businesses and 0 authority rows, so the approval system is
--     dead there too.
--
--     It survived the existing suite because 46_timesheet_approval_lock.sql
--     drives the lifecycle with a direct
--     `UPDATE timesheets SET status='approved'` -- which never touches the
--     approvals row and therefore never reaches the gate.
--
-- (2) ANY BUSINESS MEMBER CAN SELF-GRANT UNLIMITED APPROVAL AUTHORITY.
--     064 created `authority_managing` as FOR ALL with only a membership
--     predicate and no role check, and 998 blanket-granted INSERT/UPDATE/DELETE
--     on the table to authenticated. Reproduced as an ordinary `staff` member:
--
--       insert into authority_graph(... approval_limit NULL ...) -> 1 row
--       can_approve(business, self, 'timesheet', 999999999)
--         -> can = true, reason = 'within direct authority'
--
--     A NULL approval_limit means unlimited, so the member could approve any
--     amount -- including their own timesheet. This is privilege escalation and
--     it is reachable directly through PostgREST.
--
-- Fix: seed a business-wide approval authority for the roles that already
-- decide approvals (owner/admin/manager), teach can_approve + route_work a '*'
-- wildcard for that business-wide row, and restrict writes to owner/admin.
--
-- The wildcard is additive: an exact entity_type row still wins over it, so
-- per-type limits keep working.

-- ---------------------------------------------------------------------------
-- 1. Business-wide approval authority for the deciding roles.
--    '*' matches every entity type. approval_limit NULL = unlimited, which is
--    correct for the owner; per-type rows can still narrow it.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.seed_business_authority(p_business_id uuid)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  v_inserted integer := 0;
BEGIN
  IF p_business_id IS NULL THEN RETURN 0; END IF;

  INSERT INTO public.authority_graph (
    business_id, staff_id, entity_type, scope_type, authority_type,
    approval_limit, currency, is_active, valid_from, created_at, updated_at
  )
  SELECT s.business_id, s.id, '*', 'business', 'approve',
         NULL, COALESCE(b.base_currency, 'NGN'), true, NOW(), NOW(), NOW()
  FROM public.staff s
  JOIN public.businesses b ON b.id = s.business_id
  WHERE s.business_id = p_business_id
    AND s.role IN ('owner', 'admin', 'manager')
    AND COALESCE(s.active, s.is_active, true)
    AND NOT EXISTS (
      SELECT 1 FROM public.authority_graph ag
      WHERE ag.business_id = s.business_id
        AND ag.staff_id = s.id
        AND ag.entity_type = '*'
        AND ag.authority_type = 'approve'
        AND ag.is_active
    );
  GET DIAGNOSTICS v_inserted = ROW_COUNT;
  RETURN v_inserted;
END;
$fn$;

COMMENT ON FUNCTION public.seed_business_authority(uuid) IS
  'Seeds a business-wide (entity_type = ''*'') approve authority for each active owner/admin/manager. Idempotent.';

-- Keep it current as staff are added or their role changes. Without this a
-- business created before a manager joined would never let that manager decide.
CREATE OR REPLACE FUNCTION public.seed_authority_on_staff_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
BEGIN
  -- Only the roles that actually decide approvals, and only while active.
  IF NEW.business_id IS NULL THEN RETURN NEW; END IF;
  IF NEW.role NOT IN ('owner', 'admin', 'manager') THEN RETURN NEW; END IF;
  IF NOT COALESCE(NEW.active, NEW.is_active, true) THEN RETURN NEW; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.authority_graph ag
    WHERE ag.business_id = NEW.business_id
      AND ag.staff_id = NEW.id
      AND ag.entity_type = '*'
      AND ag.authority_type = 'approve'
      AND ag.is_active
  ) THEN
    INSERT INTO public.authority_graph (
      business_id, staff_id, entity_type, scope_type, authority_type,
      approval_limit, currency, is_active, valid_from, created_at, updated_at
    )
    SELECT NEW.business_id, NEW.id, '*', 'business', 'approve',
           NULL, COALESCE(b.base_currency, 'NGN'), true, NOW(), NOW(), NOW()
    FROM public.businesses b WHERE b.id = NEW.business_id;
  END IF;

  RETURN NEW;
END;
$fn$;

DROP TRIGGER IF EXISTS staff_seed_authority ON public.staff;
CREATE TRIGGER staff_seed_authority
  AFTER INSERT OR UPDATE OF role, active ON public.staff
  FOR EACH ROW EXECUTE FUNCTION public.seed_authority_on_staff_change();

-- Backfill: every business that exists today gets its deciding roles seeded.
DO $do$
DECLARE r RECORD;
BEGIN
  FOR r IN SELECT id FROM public.businesses LOOP
    BEGIN
      PERFORM public.seed_business_authority(r.id);
    EXCEPTION WHEN OTHERS THEN
      -- Best-effort per business: one bad row must not abort the migration.
      NULL;
    END;
  END LOOP;
END;
$do$;

-- ---------------------------------------------------------------------------
-- 2. can_approve: honour the business-wide '*' row, exact type first.
--    Re-declared from the live definition; only the two lookups change.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.can_approve(
  p_business_id uuid, p_staff_id uuid, p_entity_type text, p_amount numeric DEFAULT 0
)
RETURNS TABLE(can boolean, via uuid, approval_limit numeric, reason text)
LANGUAGE plpgsql
STABLE SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  a RECORD; v_limit NUMERIC;
BEGIN
  PERFORM public.assert_business_access(p_business_id);

  -- Canonical tenant guard: only members of the business may use this RPC.
  -- Returns no rows when the caller is not a member; the trigger treats a
  -- missing verdict as a block, so this stays fail-closed.
  IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id) THEN
    RETURN;
  END IF;

  -- Direct authority. An exact entity_type row outranks the business-wide '*'.
  SELECT * INTO a FROM public.authority_graph ag
  WHERE ag.business_id = p_business_id AND ag.staff_id = p_staff_id
    AND (ag.entity_type = p_entity_type OR ag.entity_type = '*')
    AND ag.authority_type = 'approve' AND ag.is_active
    AND (ag.valid_until IS NULL OR ag.valid_until > NOW())
  ORDER BY (ag.entity_type = p_entity_type) DESC, ag.approval_limit DESC NULLS LAST
  LIMIT 1;

  IF a.id IS NOT NULL THEN
    v_limit := COALESCE(a.approval_limit, p_amount); -- NULL limit = unlimited
    IF p_amount <= v_limit THEN
      RETURN QUERY SELECT TRUE, a.staff_id, a.approval_limit,
        CASE WHEN a.entity_type = '*' AND a.entity_type IS DISTINCT FROM p_entity_type
             THEN 'within business-wide authority'
             ELSE 'within direct authority' END;
      RETURN;
    END IF;
  END IF;

  -- Delegation: someone delegated their authority to this staff member.
  SELECT * INTO a FROM public.authority_graph ag
  WHERE ag.business_id = p_business_id AND ag.delegate_to = p_staff_id
    AND (ag.entity_type = p_entity_type OR ag.entity_type = '*')
    AND ag.authority_type = 'approve'
    AND ag.delegation_active AND ag.is_active
    AND (ag.valid_until IS NULL OR ag.valid_until > NOW())
  ORDER BY (ag.entity_type = p_entity_type) DESC, ag.approval_limit DESC NULLS LAST
  LIMIT 1;

  IF a.id IS NOT NULL THEN
    v_limit := COALESCE(a.approval_limit, p_amount);
    IF p_amount <= v_limit THEN
      RETURN QUERY SELECT TRUE, a.staff_id, a.approval_limit,
        CONCAT('via delegation from ', a.staff_id);
      RETURN;
    END IF;
  END IF;

  RETURN QUERY SELECT FALSE, NULL::UUID, NULL::NUMERIC, 'no matching authority';
END;
$function$;

-- ---------------------------------------------------------------------------
-- 3. route_work: route to the wildcard approver too.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.route_work(
  p_business_id uuid, p_request_type text, p_entity_type text, p_entity_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_route_id UUID; v_approver UUID;
BEGIN
  PERFORM public.assert_business_access(p_business_id);

  IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id) THEN
    RETURN NULL;
  END IF;

  SELECT ag.staff_id INTO v_approver FROM public.authority_graph ag
  WHERE ag.business_id = p_business_id
    AND (ag.entity_type = p_entity_type OR ag.entity_type = '*')
    AND ag.authority_type = 'approve' AND ag.is_active
  ORDER BY (ag.entity_type = p_entity_type) DESC, ag.approval_limit DESC NULLS LAST
  LIMIT 1;

  INSERT INTO public.work_routes (business_id, request_type, entity_type, entity_id,
    owner_id, approver_id, status, created_at)
  VALUES (p_business_id, p_request_type, p_entity_type, p_entity_id,
    v_approver, v_approver, 'open', NOW())
  RETURNING id INTO v_route_id;

  RETURN v_route_id;
END;
$function$;

-- ---------------------------------------------------------------------------
-- 4. Close the self-grant escalation.
--    Membership alone was enough to INSERT/UPDATE/DELETE any authority row,
--    including one granting yourself an unlimited approval limit.
--    Writes are now owner/admin only, in their own business. Reads stay
--    membership-wide so the organogram still renders.
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS authority_managing ON public.authority_graph;
CREATE POLICY authority_managing ON public.authority_graph
  FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.get_current_staff() cs
      WHERE cs.business_id = authority_graph.business_id
        AND cs.role IN ('owner', 'admin')
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.get_current_staff() cs
      WHERE cs.business_id = authority_graph.business_id
        AND cs.role IN ('owner', 'admin')
    )
  );

-- Defense in depth: the 998 blanket grant hands the table verbs to
-- authenticated, so the policy above is the only thing stopping a member.
-- Keep the SELECT grant (the UI reads it) and drop the write verbs; the
-- seeding trigger and the offboarding path are SECURITY DEFINER and are
-- unaffected by these grants.
REVOKE INSERT, UPDATE, DELETE ON public.authority_graph FROM authenticated;
GRANT SELECT ON public.authority_graph TO authenticated;

-- Grants for the new/changed RPCs. seed_business_authority is called by the
-- trigger and by operators; it is not a client entry point, so anon is denied.
REVOKE ALL ON FUNCTION public.seed_business_authority(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.seed_business_authority(uuid) TO authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 5. decide_timesheet: record WHO decided, before the status update.
--
--    Third defect in the same chain. enforce_approval_on_status_change resolves
--    the actor from approval_actions (the pattern Approvals.tsx follows), and
--    falls back to NEW.requester_id when no action row exists. decide_timesheet
--    never wrote an action row, so the gate evaluated the REQUESTER's authority
--    -- i.e. the person who submitted the timesheet, not the person approving
--    it. With the requester being an ordinary staff member that is a permanent
--    block even after authority is seeded:
--
--      ERROR: Approval blocked: no matching authority
--      CONTEXT: ... decide_timesheet(uuid,text,uuid,text) line 48
--
--    Recording the decision first makes the trigger evaluate the real approver.
--    It also closes the audit gap: approval_actions is the record of who
--    decided what, and a decision with no row leaves no trace.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.decide_timesheet(
  p_timesheet_id uuid, p_decision text, p_approver_id uuid DEFAULT NULL, p_reason text DEFAULT NULL
)
RETURNS TABLE(id uuid, status text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  ts RECORD;
  v_staff RECORD;
  v_step integer;
BEGIN
  IF p_decision NOT IN ('approved', 'rejected') THEN
    RAISE EXCEPTION 'Decision must be approved or rejected';
  END IF;

  SELECT s.id, s.business_id, s.role INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid() AND COALESCE(s.is_active, s.active, true)
  LIMIT 1;

  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  -- A caller may only attribute a decision to themselves.
  IF p_approver_id IS NOT NULL AND p_approver_id IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO ts FROM public.timesheets WHERE timesheets.id = p_timesheet_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Timesheet not found' USING ERRCODE = 'P0002';
  END IF;

  IF ts.business_id IS DISTINCT FROM v_staff.business_id
     OR v_staff.role NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF ts.status <> 'submitted' THEN
    RAISE EXCEPTION 'Only submitted timesheets can be decided';
  END IF;

  -- Record the decision BEFORE the status flips, so the enforcement trigger
  -- reads the real approver instead of falling back to the requester.
  IF ts.approval_id IS NOT NULL THEN
    SELECT COALESCE(a.current_step, 1) INTO v_step
    FROM public.approvals a WHERE a.id = ts.approval_id;

    -- approval_actions.action allows approve/reject/request_info/delegate/
    -- escalate, while p_decision is approved/rejected. Map explicitly: the
    -- enforcement trigger looks for action = 'approve'.
    INSERT INTO public.approval_actions (approval_id, step, approver_id, action, comment)
    VALUES (
      ts.approval_id,
      COALESCE(v_step, 1),
      v_staff.id,
      CASE WHEN p_decision = 'approved' THEN 'approve' ELSE 'reject' END,
      p_reason
    );
  END IF;

  UPDATE public.timesheets SET
    status = p_decision,
    approved_by = v_staff.id,
    approved_at = CASE WHEN p_decision = 'approved' THEN NOW() ELSE approved_at END,
    rejection_reason = p_reason
  WHERE timesheets.id = p_timesheet_id;

  IF ts.approval_id IS NOT NULL THEN
    UPDATE public.approvals SET status = p_decision, updated_at = NOW()
    WHERE approvals.id = ts.approval_id;
  END IF;

  -- Rejection reopens the week for editing.
  IF p_decision = 'rejected' THEN
    UPDATE public.timesheets SET status = 'reopened' WHERE timesheets.id = p_timesheet_id;
  END IF;

  RETURN QUERY
    SELECT t.id, t.status FROM public.timesheets t WHERE t.id = p_timesheet_id;
END;
$function$;

-- ---------------------------------------------------------------------------
-- 6. Defence in depth: session-required time-tracking RPCs were granted to anon.
--
--    Each of these resolves the caller through auth.uid(), so an anon call is
--    refused inside the function ("Not authorized") -- verified, so this is NOT
--    exploitable today. It is still a grant that cannot legitimately be used,
--    and it would become live the moment any future edit relaxed the internal
--    check. The grant comes from 998's blanket GRANT EXECUTE ON ALL FUNCTIONS;
--    this file sorts after it, so the revoke holds.
--
--    Trigger functions (enforce_timesheet_status_authorization,
--    timesheet_lock_flags_are_privileged) are deliberately NOT listed: they are
--    invoked by the trigger machinery, which does not consult EXECUTE.
-- ---------------------------------------------------------------------------
DO $do$
DECLARE
  v_fn text;
  v_sig text;
BEGIN
  FOREACH v_fn IN ARRAY ARRAY[
    'start_time_tracking', 'stop_time_tracking', 'get_active_time_entry',
    'request_time_off', 'approve_time_off'
  ] LOOP
    FOR v_sig IN
      SELECT pg_get_function_identity_arguments(p.oid)
      FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname = 'public' AND p.proname = v_fn
    LOOP
      -- PUBLIC as well as anon: functions are granted EXECUTE to PUBLIC by
      -- default and anon inherits it, so revoking from anon alone leaves
      -- has_function_privilege('anon', ...) = true.
      EXECUTE format('REVOKE EXECUTE ON FUNCTION public.%I(%s) FROM PUBLIC', v_fn, v_sig);
      EXECUTE format('REVOKE EXECUTE ON FUNCTION public.%I(%s) FROM anon', v_fn, v_sig);
      EXECUTE format('GRANT EXECUTE ON FUNCTION public.%I(%s) TO authenticated, service_role', v_fn, v_sig);
    END LOOP;
  END LOOP;
END;
$do$;
