-- Complete the manual payroll preparation and controlled closeout workflow.
-- This does not initiate bank transfers or calculate statutory tax from assumptions:
-- authorized payroll staff enter/verify statutory deductions, and "paid" records
-- an external payment reference after settlement.

ALTER TABLE public.payroll_runs
  ADD COLUMN IF NOT EXISTS created_by UUID REFERENCES public.staff(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS paid_by UUID REFERENCES public.staff(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS payment_reference TEXT;

-- The legacy 031/072 policies granted every business member access to payroll
-- runs/items. Remove those broad policies: payroll data is confidential and
-- all writes now go through the guarded SECURITY DEFINER workflow RPCs.
DROP POLICY IF EXISTS "Staff can access payroll" ON public.payroll_runs;
DROP POLICY IF EXISTS "Payroll viewable by owners" ON public.payroll_runs;
DROP POLICY IF EXISTS payroll_runs_owner_admin_read ON public.payroll_runs;
DROP POLICY IF EXISTS payroll_runs_finance_read ON public.payroll_runs;
DROP POLICY IF EXISTS payroll_runs_owner_admin_insert ON public.payroll_runs;
DROP POLICY IF EXISTS payroll_runs_owner_admin_delete_draft ON public.payroll_runs;
-- Managers have explicit payroll.view permission and may see run-level totals,
-- but employee-level salary lines remain owner/admin-only below.
CREATE POLICY payroll_runs_finance_read
  ON public.payroll_runs FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.staff s
     WHERE s.user_id = auth.uid()
       AND s.business_id = payroll_runs.business_id
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
       AND s.role IN ('owner', 'admin', 'manager')
  ));
CREATE POLICY payroll_runs_owner_admin_insert
  ON public.payroll_runs FOR INSERT TO authenticated
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.staff s
     WHERE s.user_id = auth.uid()
       AND s.id = payroll_runs.created_by
       AND s.business_id = payroll_runs.business_id
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
       AND s.role IN ('owner', 'admin')
  ));
CREATE POLICY payroll_runs_owner_admin_delete_draft
  ON public.payroll_runs FOR DELETE TO authenticated
  USING (status = 'draft' AND EXISTS (
    SELECT 1 FROM public.staff s
     WHERE s.user_id = auth.uid()
       AND s.business_id = payroll_runs.business_id
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
       AND s.role IN ('owner', 'admin')
  ));

DROP POLICY IF EXISTS "payroll_items business read" ON public.payroll_items;
DROP POLICY IF EXISTS "payroll_items business write" ON public.payroll_items;
DROP POLICY IF EXISTS payroll_items_owner_admin_read ON public.payroll_items;
CREATE POLICY payroll_items_owner_admin_read
  ON public.payroll_items FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1
      FROM public.payroll_runs pr
      JOIN public.staff s ON s.business_id = pr.business_id
     WHERE pr.id = payroll_items.payroll_run_id
       AND s.user_id = auth.uid()
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
       AND s.role IN ('owner', 'admin')
  ));

DROP POLICY IF EXISTS "Staff can access payroll entries" ON public.payroll_entries;
DROP POLICY IF EXISTS payroll_entries_owner_admin_read ON public.payroll_entries;
CREATE POLICY payroll_entries_owner_admin_read
  ON public.payroll_entries FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1
      FROM public.payroll_runs pr
      JOIN public.staff s ON s.business_id = pr.business_id
     WHERE pr.id = payroll_entries.payroll_run_id
       AND s.user_id = auth.uid()
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
       AND s.role IN ('owner', 'admin')
  ));

REVOKE INSERT, UPDATE, DELETE ON public.payroll_items, public.payroll_entries FROM authenticated;


CREATE OR REPLACE FUNCTION public.add_payroll_item(
  p_payroll_run_id UUID,
  p_staff_id UUID,
  p_basic_salary NUMERIC,
  p_allowances NUMERIC DEFAULT 0,
  p_overtime NUMERIC DEFAULT 0,
  p_bonuses NUMERIC DEFAULT 0,
  p_pension NUMERIC DEFAULT 0,
  p_paye NUMERIC DEFAULT 0,
  p_nhf NUMERIC DEFAULT 0,
  p_nsitf NUMERIC DEFAULT 0,
  p_other_deductions NUMERIC DEFAULT 0
) RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_employee public.staff%ROWTYPE;
  v_run public.payroll_runs%ROWTYPE;
  v_item_id UUID;
  v_gross NUMERIC(15,2);
  v_deductions NUMERIC(15,2);
  v_actor_count INTEGER;
BEGIN
  -- Resolve the target run first; membership/role must be checked in its
  -- business, not whichever staff row PostgreSQL happens to return first.
  SELECT * INTO v_run FROM public.payroll_runs WHERE id = p_payroll_run_id FOR UPDATE;
  IF v_run.id IS NULL THEN
    RAISE EXCEPTION 'Payroll run not found' USING ERRCODE = '42501';
  END IF;

  SELECT COUNT(*) INTO v_actor_count FROM public.staff
   WHERE user_id = auth.uid()
     AND business_id = v_run.business_id
     AND COALESCE(is_active, true) AND COALESCE(active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target payroll business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_actor FROM public.staff
   WHERE user_id = auth.uid()
     AND business_id = v_run.business_id
     AND COALESCE(is_active, true) AND COALESCE(active, true)
   FOR UPDATE;
  IF v_actor.id IS NULL OR v_actor.role NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Not authorized to manage payroll' USING ERRCODE = '42501';
  END IF;
  IF v_run.status <> 'draft' THEN
    RAISE EXCEPTION 'Payroll items can only be changed while the run is draft' USING ERRCODE = '55000';
  END IF;

  SELECT * INTO v_employee FROM public.staff
   WHERE id = p_staff_id
     AND business_id = v_actor.business_id
     AND COALESCE(is_active, active, true);
  IF v_employee.id IS NULL THEN
    RAISE EXCEPTION 'Employee is not active in this business' USING ERRCODE = '42501';
  END IF;

  IF p_basic_salary IS NULL OR p_basic_salary < 0
     OR COALESCE(p_allowances,0) < 0 OR COALESCE(p_overtime,0) < 0
     OR COALESCE(p_bonuses,0) < 0 OR COALESCE(p_pension,0) < 0
     OR COALESCE(p_paye,0) < 0 OR COALESCE(p_nhf,0) < 0
     OR COALESCE(p_nsitf,0) < 0 OR COALESCE(p_other_deductions,0) < 0 THEN
    RAISE EXCEPTION 'Payroll amounts must be non-negative' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(p_payroll_run_id::text || ':' || p_staff_id::text, 0));
  IF EXISTS (SELECT 1 FROM public.payroll_items WHERE payroll_run_id = p_payroll_run_id AND staff_id = p_staff_id) THEN
    RAISE EXCEPTION 'Employee already has a line in this payroll run' USING ERRCODE = '23505';
  END IF;

  v_gross := ROUND(p_basic_salary + COALESCE(p_allowances,0) + COALESCE(p_overtime,0) + COALESCE(p_bonuses,0), 2);
  v_deductions := ROUND(COALESCE(p_pension,0) + COALESCE(p_paye,0) + COALESCE(p_nhf,0) + COALESCE(p_nsitf,0) + COALESCE(p_other_deductions,0), 2);
  IF v_deductions > v_gross THEN
    RAISE EXCEPTION 'Total deductions cannot exceed gross pay' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.payroll_items (
    payroll_run_id, staff_id, basic_salary, allowances, overtime, bonuses,
    gross_salary, pension, paye, nhf, nsitf, other_deductions,
    total_deductions, net_salary
  ) VALUES (
    p_payroll_run_id, p_staff_id, p_basic_salary, COALESCE(p_allowances,0),
    COALESCE(p_overtime,0), COALESCE(p_bonuses,0), v_gross,
    COALESCE(p_pension,0), COALESCE(p_paye,0), COALESCE(p_nhf,0),
    COALESCE(p_nsitf,0), COALESCE(p_other_deductions,0), v_deductions,
    ROUND(v_gross - v_deductions, 2)
  ) RETURNING id INTO v_item_id;

  RETURN v_item_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.transition_payroll_run(
  p_payroll_run_id UUID,
  p_transition TEXT,
  p_payment_reference TEXT DEFAULT NULL
) RETURNS public.payroll_runs
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_run public.payroll_runs%ROWTYPE;
  v_item_count INTEGER;
  v_actor_count INTEGER;
BEGIN
  SELECT * INTO v_run FROM public.payroll_runs WHERE id = p_payroll_run_id FOR UPDATE;
  IF v_run.id IS NULL THEN
    RAISE EXCEPTION 'Payroll run not found' USING ERRCODE = '42501';
  END IF;

  SELECT COUNT(*) INTO v_actor_count FROM public.staff
   WHERE user_id = auth.uid()
     AND business_id = v_run.business_id
     AND COALESCE(is_active, true) AND COALESCE(active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target payroll business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_actor FROM public.staff
   WHERE user_id = auth.uid()
     AND business_id = v_run.business_id
     AND COALESCE(is_active, true) AND COALESCE(active, true)
   FOR UPDATE;
  IF v_actor.id IS NULL OR v_actor.role NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Not authorized to transition payroll' USING ERRCODE = '42501';
  END IF;

  IF p_transition = 'calculate' THEN
    IF v_run.status <> 'draft' THEN
      RAISE EXCEPTION 'Only draft payroll runs can be calculated' USING ERRCODE = '55000';
    END IF;
    SELECT COUNT(*) INTO v_item_count FROM public.payroll_items WHERE payroll_run_id = p_payroll_run_id;
    IF v_item_count = 0 THEN
      RAISE EXCEPTION 'Add at least one employee before calculating payroll' USING ERRCODE = '23514';
    END IF;
    UPDATE public.payroll_runs pr
       SET total_gross = COALESCE(x.gross,0),
           total_deductions = COALESCE(x.deductions,0),
           total_net = COALESCE(x.net,0),
           status = 'calculated'
      FROM (
        SELECT SUM(gross_salary) AS gross,
               SUM(total_deductions) AS deductions,
               SUM(net_salary) AS net
          FROM public.payroll_items
         WHERE payroll_run_id = p_payroll_run_id
      ) x
     WHERE pr.id = p_payroll_run_id
     RETURNING * INTO v_run;
  ELSIF p_transition = 'approve' THEN
    IF v_run.status <> 'calculated' THEN
      RAISE EXCEPTION 'Only calculated payroll runs can be approved' USING ERRCODE = '55000';
    END IF;
    UPDATE public.payroll_runs
       SET status = 'approved', approved_by = v_actor.id
     WHERE id = p_payroll_run_id
     RETURNING * INTO v_run;
  ELSIF p_transition = 'paid' THEN
    IF v_run.status <> 'approved' THEN
      RAISE EXCEPTION 'Only approved payroll runs can be reconciled as paid' USING ERRCODE = '55000';
    END IF;
    IF NULLIF(BTRIM(p_payment_reference), '') IS NULL THEN
      RAISE EXCEPTION 'External payment reference is required to record payroll as paid' USING ERRCODE = '22023';
    END IF;
    UPDATE public.payroll_runs
       SET status = 'paid',
           paid_at = NOW(),
           paid_by = v_actor.id,
           payment_reference = BTRIM(p_payment_reference)
     WHERE id = p_payroll_run_id
     RETURNING * INTO v_run;
  ELSE
    RAISE EXCEPTION 'Unsupported payroll transition' USING ERRCODE = '22023';
  END IF;

  RETURN v_run;
END;
$$;

REVOKE ALL ON FUNCTION public.add_payroll_item(UUID, UUID, NUMERIC, NUMERIC, NUMERIC, NUMERIC, NUMERIC, NUMERIC, NUMERIC, NUMERIC, NUMERIC) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.transition_payroll_run(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.add_payroll_item(UUID, UUID, NUMERIC, NUMERIC, NUMERIC, NUMERIC, NUMERIC, NUMERIC, NUMERIC, NUMERIC, NUMERIC) TO authenticated;
GRANT EXECUTE ON FUNCTION public.transition_payroll_run(UUID, TEXT, TEXT) TO authenticated;


-- Employee self-service: expose only the authenticated employee's own paid
-- payroll lines. The RPC returns no bank account data and never exposes draft,
-- calculated, or merely approved payroll.
-- Active-business self-service: do not aggregate a user's payslips
-- across subsidiaries when the user has multiple staff memberships.
DROP FUNCTION IF EXISTS public.get_my_paid_payslips();

CREATE OR REPLACE FUNCTION public.get_my_paid_payslips(p_business_id UUID)
RETURNS TABLE (
  payroll_run_id UUID,
  period_start DATE,
  period_end DATE,
  paid_at TIMESTAMPTZ,
  payment_reference TEXT,
  basic_salary NUMERIC,
  allowances NUMERIC,
  overtime NUMERIC,
  bonuses NUMERIC,
  gross_salary NUMERIC,
  pension NUMERIC,
  paye NUMERIC,
  nhf NUMERIC,
  nsitf NUMERIC,
  other_deductions NUMERIC,
  total_deductions NUMERIC,
  net_salary NUMERIC
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO public, auth, pg_temp
AS $$
  SELECT
    pr.id,
    pr.period_start,
    pr.period_end,
    pr.paid_at,
    pr.payment_reference,
    pi.basic_salary,
    pi.allowances,
    pi.overtime,
    pi.bonuses,
    pi.gross_salary,
    pi.pension,
    pi.paye,
    pi.nhf,
    pi.nsitf,
    pi.other_deductions,
    pi.total_deductions,
    pi.net_salary
  FROM public.staff s
  JOIN public.payroll_items pi ON pi.staff_id = s.id
  JOIN public.payroll_runs pr
    ON pr.id = pi.payroll_run_id
   AND pr.business_id = s.business_id
   AND pr.status = 'paid'
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
    AND (
      SELECT COUNT(*)
      FROM public.staff same_business
      WHERE same_business.user_id = auth.uid()
        AND same_business.business_id = p_business_id
        AND COALESCE(same_business.is_active, true)
        AND COALESCE(same_business.active, true)
    ) = 1
  ORDER BY pr.period_end DESC, pr.paid_at DESC;
$$;

REVOKE ALL ON FUNCTION public.get_my_paid_payslips(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_paid_payslips(UUID) TO authenticated;
