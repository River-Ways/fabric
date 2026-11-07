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

-- Employment contracts are visible to the employee concerned and to
-- owner/admin/manager staff in that same business, never the whole tenant.
DROP POLICY IF EXISTS staff_contracts_tenant_read ON public.staff_contracts;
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
