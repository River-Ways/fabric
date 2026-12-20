-- Payroll and employment-contract privacy.
-- Remove permissive policies whose OR semantics bypass narrower role/row rules.

-- Repair the live leave approval contract before tightening access.
ALTER TABLE public.leave_requests
  ADD COLUMN IF NOT EXISTS approved_by uuid REFERENCES public.staff(id),
  ADD COLUMN IF NOT EXISTS approved_at timestamptz,
  ADD COLUMN IF NOT EXISTS rejection_reason text,
  ADD COLUMN IF NOT EXISTS updated_at timestamptz DEFAULT now();

ALTER TABLE public.leave_balances
  ADD COLUMN IF NOT EXISTS updated_at timestamptz DEFAULT now();

CREATE OR REPLACE FUNCTION public.approve_leave_request(
  p_request_id uuid,
  p_approved_by uuid,
  p_comments text DEFAULT NULL
)
RETURNS public.leave_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_request public.leave_requests%ROWTYPE;
  v_staff public.staff%ROWTYPE;
BEGIN
  SELECT * INTO v_staff
  FROM public.staff
  WHERE user_id = auth.uid()
    AND COALESCE(is_active, active, true) IS TRUE
  LIMIT 1;

  IF v_staff.id IS NULL
     OR COALESCE(v_staff.role, '') NOT IN ('owner','admin','manager')
     OR p_approved_by IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_request
  FROM public.leave_requests
  WHERE id = p_request_id
    AND business_id = v_staff.business_id
  FOR UPDATE;

  IF v_request.id IS NULL OR v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Leave request is not pending';
  END IF;

  UPDATE public.leave_requests
  SET status = 'approved',
      approved_by = v_staff.id,
      approved_at = now(),
      rejection_reason = p_comments,
      updated_at = now()
  WHERE id = p_request_id;

  UPDATE public.leave_balances
  SET used_days = used_days + v_request.days_requested,
      pending_days = greatest(pending_days - v_request.days_requested, 0),
      updated_at = now()
  WHERE staff_id = v_request.staff_id
    AND leave_type_id = v_request.leave_type_id
    AND year = EXTRACT(YEAR FROM NOW())::INT;

  RETURN (SELECT lr FROM public.leave_requests lr WHERE lr.id = p_request_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.reject_leave_request(
  p_request_id uuid,
  p_approved_by uuid,
  p_reason text
)
RETURNS public.leave_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_request public.leave_requests%ROWTYPE;
  v_staff public.staff%ROWTYPE;
BEGIN
  SELECT * INTO v_staff
  FROM public.staff
  WHERE user_id = auth.uid()
    AND COALESCE(is_active, active, true) IS TRUE
  LIMIT 1;

  IF v_staff.id IS NULL
     OR COALESCE(v_staff.role, '') NOT IN ('owner','admin','manager')
     OR p_approved_by IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_request
  FROM public.leave_requests
  WHERE id = p_request_id
    AND business_id = v_staff.business_id
  FOR UPDATE;

  IF v_request.id IS NULL OR v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Leave request is not pending';
  END IF;

  UPDATE public.leave_requests
  SET status = 'rejected',
      approved_by = v_staff.id,
      approved_at = now(),
      rejection_reason = p_reason,
      updated_at = now()
  WHERE id = p_request_id;

  UPDATE public.leave_balances
  SET pending_days = greatest(pending_days - v_request.days_requested, 0),
      updated_at = now()
  WHERE staff_id = v_request.staff_id
    AND leave_type_id = v_request.leave_type_id
    AND year = EXTRACT(YEAR FROM NOW())::INT;

  RETURN (SELECT lr FROM public.leave_requests lr WHERE lr.id = p_request_id);
END;
$function$;

REVOKE ALL ON FUNCTION public.approve_leave_request(uuid, uuid, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.reject_leave_request(uuid, uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.approve_leave_request(uuid, uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reject_leave_request(uuid, uuid, text) TO authenticated;


DROP POLICY IF EXISTS payroll_business_all ON public.payroll_records;
DROP POLICY IF EXISTS payroll_select_same_business ON public.payroll_records;
DROP POLICY IF EXISTS payroll_manage_admin ON public.payroll_records;

-- Staff can see their own payroll record. Owners/admins/managers can see the
-- business payroll. No other employee can enumerate colleagues' compensation.
CREATE POLICY payroll_select_same_business
  ON public.payroll_records
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.staff target
      WHERE target.id = payroll_records.staff_id
        AND target.business_id = payroll_records.business_id
        AND (
          target.user_id = auth.uid()
          OR EXISTS (
            SELECT 1 FROM public.get_current_staff() manager
            WHERE manager.business_id = target.business_id
              AND manager.role = ANY (ARRAY['owner', 'admin', 'manager'])
          )
        )
    )
  );

-- Payroll write/management is restricted to authorized business management.
CREATE POLICY payroll_manage_admin
  ON public.payroll_records
  FOR ALL
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.staff target
      JOIN public.get_current_staff() manager
        ON manager.business_id = target.business_id
       AND manager.role = ANY (ARRAY['owner', 'admin', 'manager'])
      WHERE target.id = payroll_records.staff_id
        AND target.business_id = payroll_records.business_id
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.staff target
      JOIN public.get_current_staff() manager
        ON manager.business_id = target.business_id
       AND manager.role = ANY (ARRAY['owner', 'admin', 'manager'])
      WHERE target.id = payroll_records.staff_id
        AND target.business_id = payroll_records.business_id
    )
  );

-- SECURITY DEFINER helper avoids payroll_items policy recursion through
-- payroll_runs, whose aggregate rows are intentionally management-only.
CREATE OR REPLACE FUNCTION public.avenize_can_access_payroll_item(
  p_payroll_run_id uuid,
  p_staff_id uuid,
  p_manage boolean DEFAULT false
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.payroll_runs pr
    JOIN public.staff target
      ON target.id = p_staff_id
     AND target.business_id = pr.business_id
    JOIN public.get_current_staff() caller
      ON caller.business_id = pr.business_id
    WHERE pr.id = p_payroll_run_id
      AND (
        (p_manage AND caller.role = ANY (ARRAY['owner', 'admin', 'manager']))
        OR (
          NOT p_manage
          AND (
            target.user_id = auth.uid()
            OR caller.role = ANY (ARRAY['owner', 'admin', 'manager'])
          )
        )
      )
  );
$function$;

REVOKE ALL ON FUNCTION public.avenize_can_access_payroll_item(uuid, uuid, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.avenize_can_access_payroll_item(uuid, uuid, boolean) TO authenticated;

-- Legacy payroll items and run totals are also compensation data.
DROP POLICY IF EXISTS "payroll_items business read" ON public.payroll_items;
DROP POLICY IF EXISTS "payroll_items business write" ON public.payroll_items;
DROP POLICY IF EXISTS payroll_items_self_or_management_read ON public.payroll_items;
DROP POLICY IF EXISTS payroll_items_management_write ON public.payroll_items;

CREATE POLICY payroll_items_self_or_management_read
  ON public.payroll_items
  FOR SELECT
  TO authenticated
  USING (
    public.avenize_can_access_payroll_item(payroll_run_id, staff_id, false)
  );

CREATE POLICY payroll_items_management_write
  ON public.payroll_items
  FOR ALL
  TO authenticated
  USING (
    public.avenize_can_access_payroll_item(payroll_run_id, staff_id, true)
  )
  WITH CHECK (
    public.avenize_can_access_payroll_item(payroll_run_id, staff_id, true)
  );

-- Payroll run totals are management-only; per-person detail is handled above.
DROP POLICY IF EXISTS payroll_runs_tenant_read ON public.payroll_runs;
DROP POLICY IF EXISTS payroll_runs_manager_read ON public.payroll_runs;
DROP POLICY IF EXISTS payroll_runs_manager_delete ON public.payroll_runs;
DROP POLICY IF EXISTS payroll_runs_manager_insert ON public.payroll_runs;
DROP POLICY IF EXISTS payroll_runs_manager_update ON public.payroll_runs;

CREATE POLICY payroll_runs_manager_read
  ON public.payroll_runs
  FOR SELECT
  TO authenticated
  USING (
    business_id = (
      SELECT cs.business_id FROM public.get_current_staff() cs
      WHERE cs.role = ANY (ARRAY['owner', 'admin', 'manager'])
      LIMIT 1
    )
  );

CREATE POLICY payroll_runs_manager_write
  ON public.payroll_runs
  FOR ALL
  TO authenticated
  USING (
    business_id = (
      SELECT cs.business_id FROM public.get_current_staff() cs
      WHERE cs.role = ANY (ARRAY['owner', 'admin', 'manager'])
      LIMIT 1
    )
  )
  WITH CHECK (
    business_id = (
      SELECT cs.business_id FROM public.get_current_staff() cs
      WHERE cs.role = ANY (ARRAY['owner', 'admin', 'manager'])
      LIMIT 1
    )
  );

-- The newer Avenize payroll tables had the same tenant-wide policy shape.
DROP POLICY IF EXISTS avenize_payroll_runs_select ON public.avenize_payroll_runs;
DROP POLICY IF EXISTS avenize_payroll_runs_insert ON public.avenize_payroll_runs;
DROP POLICY IF EXISTS avenize_payroll_runs_update ON public.avenize_payroll_runs;
DROP POLICY IF EXISTS avenize_payroll_runs_management_all ON public.avenize_payroll_runs;

CREATE POLICY avenize_payroll_runs_management_all
  ON public.avenize_payroll_runs
  FOR ALL
  TO authenticated
  USING (
    business_id = (
      SELECT cs.business_id FROM public.get_current_staff() cs
      WHERE cs.role = ANY (ARRAY['owner', 'admin', 'manager'])
      LIMIT 1
    )
  )
  WITH CHECK (
    business_id = (
      SELECT cs.business_id FROM public.get_current_staff() cs
      WHERE cs.role = ANY (ARRAY['owner', 'admin', 'manager'])
      LIMIT 1
    )
  );

DROP POLICY IF EXISTS avenize_payroll_lines_select ON public.avenize_payroll_lines;
DROP POLICY IF EXISTS avenize_payroll_lines_insert ON public.avenize_payroll_lines;
DROP POLICY IF EXISTS avenize_payroll_lines_update ON public.avenize_payroll_lines;
DROP POLICY IF EXISTS avenize_payroll_lines_self_or_management_read ON public.avenize_payroll_lines;
DROP POLICY IF EXISTS avenize_payroll_lines_management_write ON public.avenize_payroll_lines;

CREATE POLICY avenize_payroll_lines_self_or_management_read
  ON public.avenize_payroll_lines
  FOR SELECT
  TO authenticated
  USING (
    business_id IN (SELECT cs.business_id FROM public.get_current_staff() cs)
    AND (
      (
        employee_id IS NOT NULL
        AND EXISTS (
          SELECT 1 FROM public.staff target
          WHERE target.id = avenize_payroll_lines.employee_id
            AND target.business_id = avenize_payroll_lines.business_id
            AND (
              target.user_id = auth.uid()
              OR EXISTS (
                SELECT 1 FROM public.get_current_staff() manager
                WHERE manager.business_id = target.business_id
                  AND manager.role = ANY (ARRAY['owner', 'admin', 'manager'])
              )
            )
        )
      )
      OR (
        employee_id IS NULL
        AND EXISTS (
          SELECT 1 FROM public.get_current_staff() manager
          WHERE manager.business_id = avenize_payroll_lines.business_id
            AND manager.role = ANY (ARRAY['owner', 'admin', 'manager'])
        )
      )
    )
  );

CREATE POLICY avenize_payroll_lines_management_write
  ON public.avenize_payroll_lines
  FOR ALL
  TO authenticated
  USING (
    business_id = (
      SELECT cs.business_id FROM public.get_current_staff() cs
      WHERE cs.role = ANY (ARRAY['owner', 'admin', 'manager'])
      LIMIT 1
    )
  )
  WITH CHECK (
    business_id = (
      SELECT cs.business_id FROM public.get_current_staff() cs
      WHERE cs.role = ANY (ARRAY['owner', 'admin', 'manager'])
      LIMIT 1
    )
    AND (
      employee_id IS NULL
      OR EXISTS (
        SELECT 1 FROM public.staff target
        WHERE target.id = avenize_payroll_lines.employee_id
          AND target.business_id = avenize_payroll_lines.business_id
      )
    )
  );

-- Leave balances, requests, attendance, and performance reviews contain
-- personal HR information. Remove permissive and legacy self-write policies.
DROP POLICY IF EXISTS leave_balances_tenant_read ON public.leave_balances;
DROP POLICY IF EXISTS "Staff access own leave_balances" ON public.leave_balances;
DROP POLICY IF EXISTS "Staff can view own balances" ON public.leave_balances;
DROP POLICY IF EXISTS "Admins can manage balances" ON public.leave_balances;
DROP POLICY IF EXISTS leave_balances_self_read ON public.leave_balances;
DROP POLICY IF EXISTS leave_balances_manager_all ON public.leave_balances;

CREATE POLICY leave_balances_self_read
  ON public.leave_balances
  FOR SELECT
  TO authenticated
  USING (
    staff_id IN (SELECT cs.id FROM public.get_current_staff() cs)
  );

CREATE POLICY leave_balances_manager_all
  ON public.leave_balances
  FOR ALL
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.staff target
      WHERE target.id = leave_balances.staff_id
        AND target.business_id IN (
          SELECT cs.business_id FROM public.get_current_staff() cs
          WHERE cs.role = ANY (ARRAY['owner', 'admin', 'manager'])
        )
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.staff target
      WHERE target.id = leave_balances.staff_id
        AND target.business_id IN (
          SELECT cs.business_id FROM public.get_current_staff() cs
          WHERE cs.role = ANY (ARRAY['owner', 'admin', 'manager'])
        )
    )
  );

DROP POLICY IF EXISTS leave_requests_tenant_read ON public.leave_requests;
DROP POLICY IF EXISTS "Leave requests same business" ON public.leave_requests;
DROP POLICY IF EXISTS "Staff access own leave_requests" ON public.leave_requests;
DROP POLICY IF EXISTS "Staff can view own leave requests" ON public.leave_requests;
DROP POLICY IF EXISTS "Staff can create leave requests" ON public.leave_requests;
DROP POLICY IF EXISTS "Staff can update own pending requests" ON public.leave_requests;
DROP POLICY IF EXISTS "Admins can manage all leave requests" ON public.leave_requests;
DROP POLICY IF EXISTS leave_requests_self_update ON public.leave_requests;
DROP POLICY IF EXISTS leave_requests_self_insert ON public.leave_requests;
DROP POLICY IF EXISTS leave_requests_self_read ON public.leave_requests;
DROP POLICY IF EXISTS leave_requests_manager_all ON public.leave_requests;
DROP POLICY IF EXISTS leave_requests_manager_read ON public.leave_requests;

CREATE POLICY leave_requests_manager_read
  ON public.leave_requests
  FOR SELECT
  TO authenticated
  USING (
    business_id IN (
      SELECT cs.business_id FROM public.get_current_staff() cs
      WHERE cs.role = ANY (ARRAY['owner', 'admin', 'manager'])
    )
  );

CREATE POLICY leave_requests_self_insert
  ON public.leave_requests
  FOR INSERT
  TO authenticated
  WITH CHECK (
    staff_id IN (SELECT cs.id FROM public.get_current_staff() cs)
    AND business_id IN (SELECT cs.business_id FROM public.get_current_staff() cs)
    AND status = 'pending'
    AND approved_by IS NULL
    AND approved_at IS NULL
  );

CREATE POLICY leave_requests_self_read
  ON public.leave_requests
  FOR SELECT
  TO authenticated
  USING (
    staff_id IN (SELECT cs.id FROM public.get_current_staff() cs)
  );

-- Employees use clock_in_staff/clock_out_staff RPCs; direct table writes are
-- reserved for authorized management. This prevents clients forging GPS,
-- verification, timestamps, work hours, or correction metadata.
DROP POLICY IF EXISTS attendance_records_tenant_read ON public.attendance_records;
DROP POLICY IF EXISTS "Staff access own attendance" ON public.attendance_records;
DROP POLICY IF EXISTS "Staff can view own attendance" ON public.attendance_records;
DROP POLICY IF EXISTS "Staff can check in/out" ON public.attendance_records;
DROP POLICY IF EXISTS "Staff can update own records" ON public.attendance_records;
DROP POLICY IF EXISTS "Admins can manage all attendance" ON public.attendance_records;
DROP POLICY IF EXISTS attendance_records_self_insert ON public.attendance_records;
DROP POLICY IF EXISTS attendance_records_self_update ON public.attendance_records;
DROP POLICY IF EXISTS attendance_records_select ON public.attendance_records;
DROP POLICY IF EXISTS attendance_records_manager_all ON public.attendance_records;

CREATE POLICY attendance_records_select
  ON public.attendance_records
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.staff target
      WHERE target.id = attendance_records.staff_id
        AND (
          target.user_id = auth.uid()
          OR EXISTS (
            SELECT 1
            FROM public.get_current_staff() manager
            WHERE manager.business_id = target.business_id
              AND manager.role = ANY (ARRAY['owner', 'admin', 'manager', 'team_lead'])
          )
        )
    )
  );

CREATE POLICY attendance_records_manager_all
  ON public.attendance_records
  FOR ALL
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.staff target
      WHERE target.id = attendance_records.staff_id
        AND target.business_id IN (
          SELECT manager.business_id FROM public.get_current_staff() manager
          WHERE manager.role = ANY (ARRAY['owner', 'admin', 'manager'])
        )
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.staff target
      WHERE target.id = attendance_records.staff_id
        AND target.business_id IN (
          SELECT manager.business_id FROM public.get_current_staff() manager
          WHERE manager.role = ANY (ARRAY['owner', 'admin', 'manager'])
        )
    )
  );

DROP POLICY IF EXISTS performance_reviews_tenant_read ON public.performance_reviews;
DROP POLICY IF EXISTS "Staff access own performance" ON public.performance_reviews;
DROP POLICY IF EXISTS performance_reviews_self_read ON public.performance_reviews;
DROP POLICY IF EXISTS performance_reviews_manager_all ON public.performance_reviews;

CREATE POLICY performance_reviews_self_read
  ON public.performance_reviews
  FOR SELECT
  TO authenticated
  USING (
    staff_id IN (SELECT cs.id FROM public.get_current_staff() cs)
  );

CREATE POLICY performance_reviews_manager_all
  ON public.performance_reviews
  FOR ALL
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.staff target
      WHERE target.id = performance_reviews.staff_id
        AND target.business_id IN (
          SELECT cs.business_id FROM public.get_current_staff() cs
          WHERE cs.role = ANY (ARRAY['owner', 'admin', 'manager'])
        )
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.staff target
      WHERE target.id = performance_reviews.staff_id
        AND target.business_id IN (
          SELECT cs.business_id FROM public.get_current_staff() cs
          WHERE cs.role = ANY (ARRAY['owner', 'admin', 'manager'])
        )
    )
  );

-- Employment contracts are visible to the employee concerned and to
-- owner/admin/manager staff in that same business, never the whole tenant.
DROP POLICY IF EXISTS staff_contracts_tenant_read ON public.staff_contracts;
DROP POLICY IF EXISTS "Staff access own contracts" ON public.staff_contracts;
DROP POLICY IF EXISTS staff_contracts_manager_all ON public.staff_contracts;
DROP POLICY IF EXISTS staff_contracts_self_or_manager_read ON public.staff_contracts;

CREATE POLICY staff_contracts_self_or_manager_read
  ON public.staff_contracts
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.staff target
      WHERE target.id = staff_contracts.staff_id
        AND target.business_id = (
          SELECT cs.business_id FROM public.get_current_staff() cs LIMIT 1
        )
        AND (
          target.user_id = auth.uid()
          OR EXISTS (
            SELECT 1
            FROM public.get_current_staff() manager
            WHERE manager.business_id = target.business_id
              AND manager.role = ANY (ARRAY['owner', 'admin', 'manager'])
          )
        )
    )
  );

CREATE POLICY staff_contracts_manager_all
  ON public.staff_contracts
  FOR ALL
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.staff target
      WHERE target.id = staff_contracts.staff_id
        AND target.business_id = (
          SELECT cs.business_id FROM public.get_current_staff() cs
          WHERE cs.role = ANY (ARRAY['owner', 'admin', 'manager'])
          LIMIT 1
        )
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.staff target
      WHERE target.id = staff_contracts.staff_id
        AND target.business_id = (
          SELECT cs.business_id FROM public.get_current_staff() cs
          WHERE cs.role = ANY (ARRAY['owner', 'admin', 'manager'])
          LIMIT 1
        )
    )
  );

-- Sensitive documents, commissions, assignments, and offboarding records.
DROP POLICY IF EXISTS "Staff access company_documents" ON public.company_documents;
DROP POLICY IF EXISTS company_documents_tenant_read ON public.company_documents;
DROP POLICY IF EXISTS company_documents_manager_insert ON public.company_documents;
DROP POLICY IF EXISTS company_documents_manager_update ON public.company_documents;
DROP POLICY IF EXISTS company_documents_manager_delete ON public.company_documents;

CREATE POLICY company_documents_tenant_read
  ON public.company_documents FOR SELECT TO authenticated
  USING (business_id IN (SELECT cs.business_id FROM public.get_current_staff() cs));
CREATE POLICY company_documents_member_insert
  ON public.company_documents FOR INSERT TO authenticated
  WITH CHECK (business_id IN (SELECT cs.business_id FROM public.get_current_staff() cs));
CREATE POLICY company_documents_manager_update
  ON public.company_documents FOR UPDATE TO authenticated
  USING (business_id IN (
    SELECT cs.business_id FROM public.get_current_staff() cs
    WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
  ))
  WITH CHECK (business_id IN (
    SELECT cs.business_id FROM public.get_current_staff() cs
    WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
  ));
CREATE POLICY company_documents_manager_delete
  ON public.company_documents FOR DELETE TO authenticated
  USING (business_id IN (
    SELECT cs.business_id FROM public.get_current_staff() cs
    WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
  ));

DROP POLICY IF EXISTS staff_access_legal_contracts ON public.legal_contracts;
DROP POLICY IF EXISTS legal_contracts_management_all ON public.legal_contracts;
CREATE POLICY legal_contracts_management_all
  ON public.legal_contracts FOR ALL TO authenticated
  USING (business_id IN (
    SELECT cs.business_id FROM public.get_current_staff() cs
    WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
  ))
  WITH CHECK (business_id IN (
    SELECT cs.business_id FROM public.get_current_staff() cs
    WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
  ));

DROP POLICY IF EXISTS receipt_documents_business_all ON public.receipt_documents;
DROP POLICY IF EXISTS receipt_documents_self_or_manager_read ON public.receipt_documents;
DROP POLICY IF EXISTS receipt_documents_manager_all ON public.receipt_documents;
CREATE POLICY receipt_documents_self_or_manager_read
  ON public.receipt_documents FOR SELECT TO authenticated
  USING (
    business_id IN (SELECT cs.business_id FROM public.get_current_staff() cs)
    AND (
      uploaded_by IN (SELECT cs.id FROM public.get_current_staff() cs)
      OR EXISTS (
        SELECT 1 FROM public.get_current_staff() manager
        WHERE manager.business_id = receipt_documents.business_id
          AND manager.role = ANY (ARRAY['owner','admin','manager'])
      )
    )
  );
CREATE POLICY receipt_documents_manager_all
  ON public.receipt_documents FOR ALL TO authenticated
  USING (business_id IN (
    SELECT cs.business_id FROM public.get_current_staff() cs
    WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
  ))
  WITH CHECK (business_id IN (
    SELECT cs.business_id FROM public.get_current_staff() cs
    WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
  ));

DROP POLICY IF EXISTS "Staff access staff_commissions" ON public.staff_commissions;
DROP POLICY IF EXISTS staff_commissions_tenant_read ON public.staff_commissions;
DROP POLICY IF EXISTS staff_commissions_self_read ON public.staff_commissions;
DROP POLICY IF EXISTS staff_commissions_manager_all ON public.staff_commissions;
CREATE POLICY staff_commissions_self_read
  ON public.staff_commissions FOR SELECT TO authenticated
  USING (staff_id IN (SELECT cs.id FROM public.get_current_staff() cs));
CREATE POLICY staff_commissions_manager_all
  ON public.staff_commissions FOR ALL TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.staff target
      WHERE target.id = staff_commissions.staff_id
        AND target.business_id IN (
          SELECT cs.business_id FROM public.get_current_staff() cs
          WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
        )
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.staff target
      WHERE target.id = staff_commissions.staff_id
        AND target.business_id IN (
          SELECT cs.business_id FROM public.get_current_staff() cs
          WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
        )
    )
  );

DROP POLICY IF EXISTS staff_assignments_tenant_all ON public.staff_assignments;
DROP POLICY IF EXISTS staff_assignments_self_read ON public.staff_assignments;
DROP POLICY IF EXISTS staff_assignments_manager_all ON public.staff_assignments;
CREATE POLICY staff_assignments_self_read
  ON public.staff_assignments FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.staff target
      WHERE target.id = staff_assignments.staff_id
        AND target.id IN (SELECT cs.id FROM public.get_current_staff() cs)
        AND target.business_id IN (SELECT cs.business_id FROM public.get_current_staff() cs)
    )
  );
CREATE POLICY staff_assignments_manager_all
  ON public.staff_assignments FOR ALL TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.staff target
      WHERE target.id = staff_assignments.staff_id
        AND target.business_id IN (
          SELECT cs.business_id FROM public.get_current_staff() cs
          WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
        )
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.staff target
      WHERE target.id = staff_assignments.staff_id
        AND target.business_id IN (
          SELECT cs.business_id FROM public.get_current_staff() cs
          WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
        )
    )
  );

DROP POLICY IF EXISTS staff_offboarding_cases_business ON public.staff_offboarding_cases;
DROP POLICY IF EXISTS staff_offboarding_cases_management_read ON public.staff_offboarding_cases;
CREATE POLICY staff_offboarding_cases_management_read
  ON public.staff_offboarding_cases FOR SELECT TO authenticated
  USING (
    business_id IN (
      SELECT cs.business_id FROM public.get_current_staff() cs
      WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
    )
    AND EXISTS (
      SELECT 1 FROM public.staff target
      WHERE target.id = staff_offboarding_cases.staff_id
        AND target.business_id = staff_offboarding_cases.business_id
    )
  );

DROP POLICY IF EXISTS staff_offboarding_items_business ON public.staff_offboarding_items;
DROP POLICY IF EXISTS staff_offboarding_items_management_read ON public.staff_offboarding_items;
CREATE POLICY staff_offboarding_items_management_read
  ON public.staff_offboarding_items FOR SELECT TO authenticated
  USING (
    business_id IN (
      SELECT cs.business_id FROM public.get_current_staff() cs
      WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
    )
    AND EXISTS (
      SELECT 1 FROM public.staff target
      WHERE target.id = staff_offboarding_items.staff_id
        AND target.business_id = staff_offboarding_items.business_id
    )
  );

DROP POLICY IF EXISTS staff_secondary_roles_self ON public.staff_secondary_roles;
DROP POLICY IF EXISTS staff_secondary_roles_self_read ON public.staff_secondary_roles;
CREATE POLICY staff_secondary_roles_self_read
  ON public.staff_secondary_roles FOR SELECT TO authenticated
  USING (staff_id IN (SELECT cs.id FROM public.get_current_staff() cs));

-- Receipt files are private. Their storage paths must resolve to a receipt row
-- owned by the caller, or the caller must be authorized business management.
DROP POLICY IF EXISTS receipts_business_select ON storage.objects;
DROP POLICY IF EXISTS receipts_business_insert ON storage.objects;
DROP POLICY IF EXISTS receipts_business_update ON storage.objects;
DROP POLICY IF EXISTS receipts_business_delete ON storage.objects;

CREATE POLICY receipts_self_or_manager_select
  ON storage.objects FOR SELECT TO authenticated
  USING (
    bucket_id = 'receipts'
    AND EXISTS (
      SELECT 1 FROM public.receipt_documents rd
      WHERE rd.storage_path = storage.objects.name
        AND rd.business_id IN (SELECT cs.business_id FROM public.get_current_staff() cs)
        AND (
          rd.uploaded_by IN (SELECT cs.id FROM public.get_current_staff() cs)
          OR EXISTS (
            SELECT 1 FROM public.get_current_staff() manager
            WHERE manager.business_id = rd.business_id
              AND manager.role = ANY (ARRAY['owner','admin','manager'])
          )
        )
    )
  );

CREATE POLICY receipts_owner_insert
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'receipts'
    AND EXISTS (
      SELECT 1 FROM public.receipt_documents rd
      WHERE rd.storage_path = storage.objects.name
        AND rd.uploaded_by IN (SELECT cs.id FROM public.get_current_staff() cs)
        AND rd.business_id IN (SELECT cs.business_id FROM public.get_current_staff() cs)
    )
  );

CREATE POLICY receipts_manager_update
  ON storage.objects FOR UPDATE TO authenticated
  USING (
    bucket_id = 'receipts'
    AND EXISTS (
      SELECT 1 FROM public.receipt_documents rd
      WHERE rd.storage_path = storage.objects.name
        AND rd.business_id IN (
          SELECT cs.business_id FROM public.get_current_staff() cs
          WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
        )
    )
  )
  WITH CHECK (
    bucket_id = 'receipts'
    AND EXISTS (
      SELECT 1 FROM public.receipt_documents rd
      WHERE rd.storage_path = storage.objects.name
        AND rd.business_id IN (
          SELECT cs.business_id FROM public.get_current_staff() cs
          WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
        )
    )
  );

CREATE POLICY receipts_manager_delete
  ON storage.objects FOR DELETE TO authenticated
  USING (
    bucket_id = 'receipts'
    AND EXISTS (
      SELECT 1 FROM public.receipt_documents rd
      WHERE rd.storage_path = storage.objects.name
        AND rd.business_id IN (
          SELECT cs.business_id FROM public.get_current_staff() cs
          WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
        )
    )
  );

DROP POLICY IF EXISTS brand_assets_member_write ON storage.objects;
DROP POLICY IF EXISTS brand_assets_manager_all ON storage.objects;
CREATE POLICY brand_assets_manager_all
  ON storage.objects FOR ALL TO authenticated
  USING (
    bucket_id = 'brand-assets'
    AND (storage.foldername(name))[1] IN (
      SELECT cs.business_id::text FROM public.get_current_staff() cs
      WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
    )
  )
  WITH CHECK (
    bucket_id = 'brand-assets'
    AND (storage.foldername(name))[1] IN (
      SELECT cs.business_id::text FROM public.get_current_staff() cs
      WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
    )
  );

-- Shared company files remain readable/uploadable by the business; destructive
-- replacement/deletion is restricted to management.
DROP POLICY IF EXISTS documents_business_update ON storage.objects;
DROP POLICY IF EXISTS documents_business_delete ON storage.objects;
CREATE POLICY documents_manager_update
  ON storage.objects FOR UPDATE TO authenticated
  USING (
    bucket_id = 'documents'
    AND split_part(name, '/', 1) IN (
      SELECT cs.business_id::text FROM public.get_current_staff() cs
      WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
    )
  )
  WITH CHECK (
    bucket_id = 'documents'
    AND split_part(name, '/', 1) IN (
      SELECT cs.business_id::text FROM public.get_current_staff() cs
      WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
    )
  );
CREATE POLICY documents_manager_delete
  ON storage.objects FOR DELETE TO authenticated
  USING (
    bucket_id = 'documents'
    AND split_part(name, '/', 1) IN (
      SELECT cs.business_id::text FROM public.get_current_staff() cs
      WHERE cs.role = ANY (ARRAY['owner','admin','manager'])
    )
  );

-- Receipt processing is uploader-scoped; final expense confirmation is
-- a management action and locks the receipt row to prevent double posting.
CREATE OR REPLACE FUNCTION public.create_receipt_upload_path(p_filename text)
RETURNS TABLE(p_receipt_id uuid, p_storage_path text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_receipt_id uuid;
  v_path text;
  v_ext text;
BEGIN
  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND COALESCE(s.is_active, s.active, true) IS TRUE
  LIMIT 1;

  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Only active business members can upload receipts.' USING ERRCODE = '42501';
  END IF;

  v_ext := lower(COALESCE(NULLIF(split_part(p_filename, '.', -1), ''), 'jpg'));
  IF v_ext NOT IN ('jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp', 'pdf') THEN
    RAISE EXCEPTION 'Unsupported file type. Use a receipt image or PDF.' USING ERRCODE = '23514';
  END IF;

  v_receipt_id := gen_random_uuid();
  v_path := v_staff.business_id::text || '/' || v_receipt_id::text || '.' || v_ext;

  INSERT INTO public.receipt_documents (id, business_id, uploaded_by, storage_path, original_filename, status)
  VALUES (v_receipt_id, v_staff.business_id, v_staff.id, v_path, p_filename, 'uploaded');

  RETURN QUERY SELECT v_receipt_id, v_path;
END;
$function$;

CREATE OR REPLACE FUNCTION public.finalize_receipt_extraction(
  p_receipt_id uuid,
  p_raw_text text,
  p_fields jsonb
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_receipt public.receipt_documents%ROWTYPE;
BEGIN
  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND COALESCE(s.is_active, s.active, true) IS TRUE
  LIMIT 1;

  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Only active business members can finalize receipts.' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_receipt
  FROM public.receipt_documents rd
  WHERE rd.id = p_receipt_id
    AND rd.business_id = v_staff.business_id
  FOR UPDATE;

  IF v_receipt.id IS NULL
     OR (v_receipt.uploaded_by IS DISTINCT FROM v_staff.id
         AND COALESCE(v_staff.role, '') NOT IN ('owner','admin','manager'))
     OR v_receipt.status NOT IN ('uploaded','processing','extracted') THEN
    RAISE EXCEPTION 'Receipt not found or not authorized.' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.receipt_documents
  SET status = 'extracted',
      raw_text = p_raw_text,
      vendor = NULLIF(p_fields->>'vendor',''),
      receipt_number = NULLIF(p_fields->>'receipt_number',''),
      receipt_date = NULLIF(p_fields->>'receipt_date','')::date,
      currency = COALESCE(NULLIF(p_fields->>'currency',''),'NGN'),
      subtotal = NULLIF(p_fields->>'subtotal','')::numeric,
      tax = NULLIF(p_fields->>'tax','')::numeric,
      discount = NULLIF(p_fields->>'discount','')::numeric,
      total = NULLIF(p_fields->>'total','')::numeric,
      payment_method = NULLIF(p_fields->>'payment_method',''),
      category = NULLIF(p_fields->>'category',''),
      expense_account = NULLIF(p_fields->>'expense_account',''),
      line_items = COALESCE(p_fields->'line_items','[]'::jsonb),
      field_confidence = COALESCE(p_fields->'field_confidence','{}'::jsonb),
      overall_confidence = NULLIF(p_fields->>'overall_confidence','')::numeric
  WHERE id = p_receipt_id;

  RETURN TRUE;
END;
$function$;

CREATE OR REPLACE FUNCTION public.confirm_receipt(p_receipt_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_receipt public.receipt_documents%ROWTYPE;
  v_entry_id uuid;
BEGIN
  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND COALESCE(s.is_active, s.active, true) IS TRUE
  LIMIT 1;

  IF v_staff.id IS NULL OR COALESCE(v_staff.role, '') NOT IN ('owner','admin','manager') THEN
    RAISE EXCEPTION 'Only active business management can confirm receipts.' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_receipt
  FROM public.receipt_documents rd
  WHERE rd.id = p_receipt_id
    AND rd.business_id = v_staff.business_id
  FOR UPDATE;

  IF v_receipt.id IS NULL THEN
    RAISE EXCEPTION 'Receipt not found.' USING ERRCODE = 'P0002';
  END IF;

  IF v_receipt.status = 'confirmed' AND v_receipt.linked_transaction_id IS NOT NULL THEN
    RETURN v_receipt.linked_transaction_id;
  END IF;

  IF v_receipt.status <> 'extracted' THEN
    RAISE EXCEPTION 'Receipt must be extracted before confirmation.' USING ERRCODE = '23514';
  END IF;

  IF v_receipt.total IS NULL OR v_receipt.total <= 0 THEN
    RAISE EXCEPTION 'A receipt needs a total amount before it can be confirmed.' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.cashflow_entries (business_id, type, category, amount, description, date, staff_id)
  VALUES (
    v_receipt.business_id,
    'expense',
    COALESCE(v_receipt.category, 'operations'),
    v_receipt.total,
    COALESCE('Receipt: ' || v_receipt.vendor, 'Receipt ' || COALESCE(v_receipt.receipt_number, p_receipt_id::text)),
    COALESCE(v_receipt.receipt_date, CURRENT_DATE),
    v_staff.id
  )
  RETURNING id INTO v_entry_id;

  UPDATE public.receipt_documents
  SET status = 'confirmed',
      linked_transaction_id = v_entry_id,
      confirmed_by = v_staff.id,
      confirmed_at = now()
  WHERE id = p_receipt_id;

  RETURN v_entry_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.reject_receipt(p_receipt_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_receipt public.receipt_documents%ROWTYPE;
BEGIN
  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND COALESCE(s.is_active, s.active, true) IS TRUE
  LIMIT 1;

  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Only active business members can reject receipts.' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_receipt
  FROM public.receipt_documents rd
  WHERE rd.id = p_receipt_id
    AND rd.business_id = v_staff.business_id
  FOR UPDATE;

  IF v_receipt.id IS NULL
     OR (v_receipt.uploaded_by IS DISTINCT FROM v_staff.id
         AND COALESCE(v_staff.role, '') NOT IN ('owner','admin','manager')) THEN
    RAISE EXCEPTION 'Receipt not found or not authorized.' USING ERRCODE = 'P0002';
  END IF;

  IF v_receipt.status NOT IN ('uploaded','processing','extracted') THEN
    RAISE EXCEPTION 'Receipt cannot be rejected in its current state.' USING ERRCODE = '23514';
  END IF;

  UPDATE public.receipt_documents
  SET status = 'rejected'
  WHERE id = p_receipt_id;

  RETURN TRUE;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_receipt_upload_path(text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.finalize_receipt_extraction(uuid,text,jsonb) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.confirm_receipt(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.reject_receipt(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_receipt_upload_path(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.finalize_receipt_extraction(uuid,text,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.confirm_receipt(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reject_receipt(uuid) TO authenticated;

-- Secondary roles are assigned by business admins, never self-granted.
DO $verify$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND (
        (tablename = 'payroll_records' AND policyname = 'payroll_business_all')
        OR (tablename = 'payroll_items' AND policyname IN ('payroll_items business read','payroll_items business write'))
        OR (tablename = 'payroll_runs' AND policyname = 'payroll_runs_tenant_read')
        OR (tablename = 'avenize_payroll_runs' AND policyname = 'avenize_payroll_runs_select')
        OR (tablename = 'avenize_payroll_lines' AND policyname = 'avenize_payroll_lines_select')
        OR (tablename = 'staff_contracts' AND policyname IN ('staff_contracts_tenant_read','Staff access own contracts'))
        OR (tablename = 'leave_balances' AND policyname IN ('leave_balances_tenant_read','Staff can view own balances','Admins can manage balances','Staff access own leave_balances'))
        OR (tablename = 'leave_requests' AND policyname IN ('Leave requests same business','leave_requests_tenant_read','leave_requests_self_update','leave_requests_manager_all','Staff can view own leave requests','Staff can create leave requests','Staff can update own pending requests','Admins can manage all leave requests','Staff access own leave_requests'))
        OR (tablename = 'attendance_records' AND policyname IN ('attendance_records_tenant_read','attendance_records_self_insert','attendance_records_self_update','Staff access own attendance','Staff can view own attendance','Staff can check in/out','Staff can update own records','Admins can manage all attendance'))
        OR (tablename = 'performance_reviews' AND policyname IN ('performance_reviews_tenant_read','Staff access own performance'))
        OR (tablename = 'company_documents' AND policyname = 'Staff access company_documents')
        OR (tablename = 'legal_contracts' AND policyname = 'staff_access_legal_contracts')
        OR (tablename = 'receipt_documents' AND policyname = 'receipt_documents_business_all')
        OR (tablename = 'staff_commissions' AND policyname IN ('Staff access staff_commissions','staff_commissions_tenant_read'))
        OR (tablename = 'staff_assignments' AND policyname = 'staff_assignments_tenant_all')
        OR (tablename = 'staff_offboarding_cases' AND policyname = 'staff_offboarding_cases_business')
        OR (tablename = 'staff_offboarding_items' AND policyname = 'staff_offboarding_items_business')
        OR (tablename = 'staff_secondary_roles' AND policyname = 'staff_secondary_roles_self')
      )
  ) THEN
    RAISE EXCEPTION 'A permissive tenant-wide or self-write HR/payroll policy remains';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'storage' AND tablename = 'objects'
      AND policyname IN (
        'receipts_business_select','receipts_business_insert','receipts_business_update','receipts_business_delete',
        'brand_assets_member_write','documents_business_update','documents_business_delete'
      )
  ) THEN
    RAISE EXCEPTION 'A permissive receipt/document storage policy remains';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='company_documents' AND policyname='company_documents_tenant_read')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='company_documents' AND policyname='company_documents_member_insert')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='legal_contracts' AND policyname='legal_contracts_management_all')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='receipt_documents' AND policyname='receipt_documents_manager_all')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='staff_commissions' AND policyname='staff_commissions_manager_all')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='staff_assignments' AND policyname='staff_assignments_manager_all')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='staff_offboarding_cases' AND policyname='staff_offboarding_cases_management_read')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='staff_offboarding_items' AND policyname='staff_offboarding_items_management_read')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='staff_secondary_roles' AND policyname='staff_secondary_roles_self_read') THEN
    RAISE EXCEPTION 'Scoped document and personnel policies are missing';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname='receipts_self_or_manager_select')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname='receipts_owner_insert')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname='receipts_manager_update')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname='receipts_manager_delete')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname='documents_manager_update')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname='documents_manager_delete')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname='brand_assets_manager_all') THEN
    RAISE EXCEPTION 'Storage policy replacements are incomplete';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='payroll_records' AND policyname='payroll_select_same_business')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='payroll_records' AND policyname='payroll_manage_admin')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='payroll_items' AND policyname='payroll_items_self_or_management_read')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='payroll_items' AND policyname='payroll_items_management_write')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='leave_requests' AND policyname='leave_requests_self_insert')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='leave_requests' AND policyname='leave_requests_manager_read')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='attendance_records' AND policyname='attendance_records_select')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='attendance_records' AND policyname='attendance_records_manager_all')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='staff_contracts' AND policyname='staff_contracts_self_or_manager_read')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='receipt_documents' AND policyname='receipt_documents_self_or_manager_read')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='staff_commissions' AND policyname='staff_commissions_self_read')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='staff_assignments' AND policyname='staff_assignments_self_read')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='staff_offboarding_cases' AND policyname='staff_offboarding_cases_management_read')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='staff_offboarding_items' AND policyname='staff_offboarding_items_management_read')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='staff_secondary_roles' AND policyname='staff_secondary_roles_self_read') THEN
    RAISE EXCEPTION 'Expected scoped HR/payroll policies are missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='leave_requests'
      AND policyname='leave_requests_self_insert'
      AND with_check ILIKE '%status%'
      AND with_check ILIKE '%approved_by%'
  ) THEN
    RAISE EXCEPTION 'Leave request self-insert is not pending-only';
  END IF;

  IF NOT has_function_privilege('authenticated','public.avenize_can_access_payroll_item(uuid,uuid,boolean)','EXECUTE')
     OR has_function_privilege('anon','public.avenize_can_access_payroll_item(uuid,uuid,boolean)','EXECUTE') THEN
    RAISE EXCEPTION 'Payroll item access helper grants are incorrect';
  END IF;

  IF NOT has_function_privilege('authenticated','public.create_receipt_upload_path(text)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.finalize_receipt_extraction(uuid,text,jsonb)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.confirm_receipt(uuid)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.reject_receipt(uuid)','EXECUTE')
     OR has_function_privilege('anon','public.confirm_receipt(uuid)','EXECUTE')
     OR has_function_privilege('anon','public.reject_receipt(uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'Receipt RPC grants are incorrect';
  END IF;

  IF NOT has_function_privilege('authenticated','public.approve_leave_request(uuid,uuid,text)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.reject_leave_request(uuid,uuid,text)','EXECUTE')
     OR has_function_privilege('anon','public.approve_leave_request(uuid,uuid,text)','EXECUTE')
     OR has_function_privilege('anon','public.reject_leave_request(uuid,uuid,text)','EXECUTE') THEN
    RAISE EXCEPTION 'Leave approval RPC grants are incorrect';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='leave_requests' AND column_name='approved_by')
     OR NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='leave_requests' AND column_name='approved_at')
     OR NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='leave_requests' AND column_name='rejection_reason')
     OR NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='leave_balances' AND column_name='updated_at') THEN
    RAISE EXCEPTION 'Leave approval schema repair is incomplete';
  END IF;

  IF position('days_requested' in pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure)) = 0
     OR position('total_days' in pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure)) > 0
     OR position('days_requested' in pg_get_functiondef('public.reject_leave_request(uuid,uuid,text)'::regprocedure)) = 0
     OR position('total_days' in pg_get_functiondef('public.reject_leave_request(uuid,uuid,text)'::regprocedure)) > 0 THEN
    RAISE EXCEPTION 'Leave approval RPCs still reference the missing total_days field';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='storage' AND tablename='objects'
      AND policyname IN ('receipts_business_select','receipts_business_insert','receipts_business_update','receipts_business_delete')
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='storage' AND tablename='objects'
      AND policyname='receipts_self_or_manager_select'
  ) THEN
    RAISE EXCEPTION 'Receipt storage privacy policies are incomplete';
  END IF;
END
$verify$;
