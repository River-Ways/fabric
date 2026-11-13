-- Close direct leave-table writes around the atomic leave lifecycle.
-- Employee submissions and manager transitions must use the SECURITY DEFINER
-- RPCs so leave balances, status and history commit as one transaction.
BEGIN;

DROP POLICY IF EXISTS "Staff access leave_types" ON public.leave_types;
DROP POLICY IF EXISTS "Staff access own leave_balances" ON public.leave_balances;
DROP POLICY IF EXISTS "Staff access own leave_requests" ON public.leave_requests;
DROP POLICY IF EXISTS "Leave requests same business" ON public.leave_requests;

CREATE POLICY leave_types_select_business_members
ON public.leave_types FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = leave_types.business_id
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
));

CREATE POLICY leave_types_insert_managers
ON public.leave_types FOR INSERT TO authenticated
WITH CHECK (EXISTS (
  SELECT 1 FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = leave_types.business_id
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
    AND s.role IN ('owner', 'admin', 'manager')
));

CREATE POLICY leave_types_update_managers
ON public.leave_types FOR UPDATE TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = leave_types.business_id
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
    AND s.role IN ('owner', 'admin', 'manager')
))
WITH CHECK (EXISTS (
  SELECT 1 FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = leave_types.business_id
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
    AND s.role IN ('owner', 'admin', 'manager')
));

CREATE POLICY leave_types_delete_managers
ON public.leave_types FOR DELETE TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = leave_types.business_id
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
    AND s.role IN ('owner', 'admin', 'manager')
));

-- Staff may read their own balances. Managers may read balances for their
-- business. No authenticated role may write balances directly.
CREATE POLICY leave_balances_select_own
ON public.leave_balances FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.staff owner_staff
  WHERE owner_staff.id = leave_balances.staff_id
    AND owner_staff.user_id = auth.uid()
    AND COALESCE(owner_staff.active, true)
    AND COALESCE(owner_staff.is_active, true)
));

CREATE POLICY leave_balances_select_managers
ON public.leave_balances FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1
  FROM public.staff employee
  JOIN public.staff actor ON actor.business_id = employee.business_id
  WHERE employee.id = leave_balances.staff_id
    AND actor.user_id = auth.uid()
    AND COALESCE(actor.active, true)
    AND COALESCE(actor.is_active, true)
    AND actor.role IN ('owner', 'admin', 'manager')
));

-- Own request visibility plus business manager visibility. No direct table
-- INSERT/UPDATE/DELETE policies: submit_leave_request and
-- transition_leave_request are the only authenticated write paths.
CREATE POLICY leave_requests_select_own
ON public.leave_requests FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.staff employee
  WHERE employee.id = leave_requests.staff_id
    AND employee.user_id = auth.uid()
    AND employee.business_id = leave_requests.business_id
    AND COALESCE(employee.active, true)
    AND COALESCE(employee.is_active, true)
));

CREATE POLICY leave_requests_select_managers
ON public.leave_requests FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.staff actor
  WHERE actor.business_id = leave_requests.business_id
    AND actor.user_id = auth.uid()
    AND COALESCE(actor.active, true)
    AND COALESCE(actor.is_active, true)
    AND actor.role IN ('owner', 'admin', 'manager')
));

-- The old non-atomic approval RPC is superseded by transition_leave_request.
-- Remove all API-role execution paths so no client can bypass balance/history
-- reservation semantics by invoking the legacy routine.
DO $$
BEGIN
  IF to_regprocedure('public.approve_leave_request(uuid,uuid,text)') IS NOT NULL THEN
    EXECUTE 'REVOKE EXECUTE ON FUNCTION public.approve_leave_request(uuid,uuid,text) FROM PUBLIC, anon, authenticated, service_role';
  END IF;
  IF to_regprocedure('public.update_leave_balance(uuid,uuid,numeric,text)') IS NOT NULL THEN
    EXECUTE 'REVOKE EXECUTE ON FUNCTION public.update_leave_balance(uuid,uuid,numeric,text) FROM PUBLIC, anon, authenticated, service_role';
  END IF;
END
$$;

COMMIT;
