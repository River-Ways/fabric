-- Payroll and employment-contract privacy.
-- Remove permissive policies whose OR semantics bypass narrower role/row rules.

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
    business_id = (
      SELECT cs.business_id FROM public.get_current_staff() cs LIMIT 1
    )
    AND (
      staff_id = (
        SELECT cs.id FROM public.get_current_staff() cs LIMIT 1
      )
      OR EXISTS (
        SELECT 1 FROM public.get_current_staff() cs
        WHERE cs.business_id = payroll_records.business_id
          AND cs.role = ANY (ARRAY['owner', 'admin', 'manager'])
      )
    )
  );

-- Payroll write/management is restricted to authorized business management.
CREATE POLICY payroll_manage_admin
  ON public.payroll_records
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
    EXISTS (
      SELECT 1
      FROM public.payroll_runs pr
      JOIN public.staff target ON target.id = payroll_items.staff_id
      WHERE pr.id = payroll_items.payroll_run_id
        AND target.business_id = pr.business_id
        AND pr.business_id = (SELECT cs.business_id FROM public.get_current_staff() cs LIMIT 1)
        AND (
          target.user_id = auth.uid()
          OR EXISTS (
            SELECT 1 FROM public.get_current_staff() manager
            WHERE manager.business_id = pr.business_id
              AND manager.role = ANY (ARRAY['owner', 'admin', 'manager'])
          )
        )
    )
  );

CREATE POLICY payroll_items_management_write
  ON public.payroll_items
  FOR ALL
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.payroll_runs pr
      WHERE pr.id = payroll_items.payroll_run_id
        AND pr.business_id = (
          SELECT cs.business_id FROM public.get_current_staff() cs
          WHERE cs.role = ANY (ARRAY['owner', 'admin', 'manager'])
          LIMIT 1
        )
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.payroll_runs pr
      JOIN public.staff target ON target.id = payroll_items.staff_id
      WHERE pr.id = payroll_items.payroll_run_id
        AND target.business_id = pr.business_id
        AND pr.business_id = (
          SELECT cs.business_id FROM public.get_current_staff() cs
          WHERE cs.role = ANY (ARRAY['owner', 'admin', 'manager'])
          LIMIT 1
        )
    )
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
    business_id = (SELECT cs.business_id FROM public.get_current_staff() cs LIMIT 1)
    AND (
      employee_id = (SELECT cs.id FROM public.get_current_staff() cs LIMIT 1)
      OR EXISTS (
        SELECT 1 FROM public.get_current_staff() manager
        WHERE manager.business_id = avenize_payroll_lines.business_id
          AND manager.role = ANY (ARRAY['owner', 'admin', 'manager'])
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

-- Leave balances and requests, attendance, and performance reviews contain
-- personal HR information. Remove the tenant-wide permissive read paths.
DROP POLICY IF EXISTS leave_balances_tenant_read ON public.leave_balances;
DROP POLICY IF EXISTS "Staff access own leave_balances" ON public.leave_balances;
DROP POLICY IF EXISTS "Staff access own leave_requests" ON public.leave_requests;
DROP POLICY IF EXISTS "Staff access own attendance" ON public.attendance_records;
DROP POLICY IF EXISTS attendance_records_self_insert ON public.attendance_records;
DROP POLICY IF EXISTS attendance_records_self_update ON public.attendance_records;
DROP POLICY IF EXISTS "Staff access own performance" ON public.performance_reviews;
DROP POLICY IF EXISTS leave_requests_tenant_read ON public.leave_requests;
DROP POLICY IF EXISTS "Leave requests same business" ON public.leave_requests;
DROP POLICY IF EXISTS leave_requests_self_update ON public.leave_requests;
DROP POLICY IF EXISTS leave_requests_self_read ON public.leave_requests;
CREATE POLICY leave_requests_self_read
  ON public.leave_requests
  FOR SELECT
  TO authenticated
  USING (
    staff_id = (SELECT cs.id FROM public.get_current_staff() cs LIMIT 1)
  );

DROP POLICY IF EXISTS attendance_records_tenant_read ON public.attendance_records;
DROP POLICY IF EXISTS performance_reviews_tenant_read ON public.performance_reviews;
DROP POLICY IF EXISTS performance_reviews_self_read ON public.performance_reviews;
CREATE POLICY performance_reviews_self_read
  ON public.performance_reviews
  FOR SELECT
  TO authenticated
  USING (
    staff_id = (SELECT cs.id FROM public.get_current_staff() cs LIMIT 1)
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

DO $verify$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'payroll_records'
      AND policyname = 'payroll_business_all'
  ) THEN
    RAISE EXCEPTION 'Permissive payroll_business_all policy remains';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'staff_contracts'
      AND policyname = 'staff_contracts_tenant_read'
  ) THEN
    RAISE EXCEPTION 'Permissive tenant-wide staff contract read policy remains';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'payroll_items'
      AND policyname IN ('payroll_items business read', 'payroll_items business write')
  ) OR EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'payroll_runs'
      AND policyname = 'payroll_runs_tenant_read'
  ) OR EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'avenize_payroll_lines'
      AND policyname = 'avenize_payroll_lines_select'
  ) OR EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'leave_requests'
      AND policyname IN ('Leave requests same business', 'leave_requests_tenant_read', 'leave_requests_self_update')
  ) OR EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('leave_balances','attendance_records','performance_reviews')
      AND policyname IN ('leave_balances_tenant_read','attendance_records_tenant_read','performance_reviews_tenant_read')
  ) THEN
    RAISE EXCEPTION 'A tenant-wide HR/payroll policy remains';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'attendance_records'
      AND policyname IN ('attendance_records_self_insert','attendance_records_self_update')
  ) THEN
    RAISE EXCEPTION 'Direct employee attendance writes remain enabled';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('leave_balances','leave_requests','attendance_records','performance_reviews')
      AND policyname IN ('Staff access own leave_balances','Staff access own leave_requests','Staff access own attendance','Staff access own performance')
  ) THEN
    RAISE EXCEPTION 'Legacy self-write HR policies remain';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'staff_contracts'
      AND policyname IN ('staff_contracts_tenant_read', 'Staff access own contracts')
  ) THEN
    RAISE EXCEPTION 'Broad staff contract policy remains';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'payroll_runs'
      AND policyname = 'payroll_runs_tenant_read'
  ) OR EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'avenize_payroll_runs'
      AND policyname = 'avenize_payroll_runs_select'
  ) OR EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'avenize_payroll_lines'
      AND policyname = 'avenize_payroll_lines_select'
  ) OR EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'attendance_records'
      AND policyname = 'attendance_records_tenant_read'
  ) OR EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'performance_reviews'
      AND policyname = 'performance_reviews_tenant_read'
  ) THEN
    RAISE EXCEPTION 'A tenant-wide payroll or HR read policy remains';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'payroll_records'
      AND policyname = 'payroll_select_same_business'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'payroll_records'
      AND policyname = 'payroll_manage_admin'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'staff_contracts'
      AND policyname = 'staff_contracts_self_or_manager_read'
  ) THEN
    RAISE EXCEPTION 'Expected scoped payroll/contract policies are missing';
  END IF;
END
$verify$;
