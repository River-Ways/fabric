-- Payroll approval is a controlled sign-off, not payment execution.
CREATE TABLE IF NOT EXISTS public.payroll_run_actions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  payroll_run_id UUID NOT NULL REFERENCES public.payroll_runs(id) ON DELETE CASCADE,
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  actor_id UUID NOT NULL REFERENCES public.staff(id) ON DELETE RESTRICT,
  previous_status TEXT NOT NULL,
  decision TEXT NOT NULL CHECK (decision = 'approved'),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_payroll_run_actions_business_created
  ON public.payroll_run_actions(business_id, created_at DESC);
ALTER TABLE public.payroll_run_actions ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS payroll_run_actions_select_active_member ON public.payroll_run_actions;
CREATE POLICY payroll_run_actions_select_finance ON public.payroll_run_actions
  FOR SELECT USING (EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = payroll_run_actions.business_id
      AND s.role IN ('owner', 'admin', 'manager')
      AND COALESCE(s.active, true) = true
      AND COALESCE(s.is_active, true) = true
  ));

-- Salary amounts and payroll run totals are finance-only, not business-wide data.
DROP POLICY IF EXISTS "Payroll viewable by owners" ON public.payroll_runs;
CREATE POLICY payroll_runs_select_finance
  ON public.payroll_runs FOR SELECT
  USING (EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = payroll_runs.business_id
      AND s.role IN ('owner', 'admin', 'manager')
      AND COALESCE(s.active, true) = true
      AND COALESCE(s.is_active, true) = true
  ));

DROP POLICY IF EXISTS "payroll_items business read" ON public.payroll_items;
DROP POLICY IF EXISTS "payroll_items business write" ON public.payroll_items;
CREATE POLICY payroll_items_select_finance
  ON public.payroll_items FOR SELECT
  USING (EXISTS (
    SELECT 1
    FROM public.payroll_runs pr
    JOIN public.staff s
      ON s.user_id = auth.uid()
     AND s.business_id = pr.business_id
     AND s.role IN ('owner', 'admin', 'manager')
     AND COALESCE(s.active, true) = true
     AND COALESCE(s.is_active, true) = true
    WHERE pr.id = payroll_items.payroll_run_id
  ));
REVOKE ALL ON public.payroll_run_actions FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.payroll_run_actions TO authenticated;

CREATE OR REPLACE FUNCTION public.approve_payroll_run(p_run_id UUID)
RETURNS TABLE (run_id UUID, status TEXT, approved_by UUID, approved_at TIMESTAMPTZ)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_run public.payroll_runs%ROWTYPE;
  v_actor_id UUID;
  v_actor_role TEXT;
  v_count INTEGER;
  v_gross NUMERIC(15,2);
  v_deductions NUMERIC(15,2);
  v_net NUMERIC(15,2);
  v_now TIMESTAMPTZ := now();
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  SELECT * INTO v_run FROM public.payroll_runs WHERE id = p_run_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Payroll run not found'; END IF;
  IF v_run.status IS DISTINCT FROM 'calculated' THEN
    RAISE EXCEPTION 'Only a calculated payroll run can be approved';
  END IF;

  SELECT s.id, s.role INTO v_actor_id, v_actor_role
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_run.business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;
  IF v_actor_id IS NULL THEN RAISE EXCEPTION 'Active membership in this payroll business is required'; END IF;
  IF COALESCE(v_actor_role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Only an owner, admin, or manager can approve payroll';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.staff creator
    WHERE creator.id = v_run.created_by
      AND creator.user_id = auth.uid()
  ) THEN
    RAISE EXCEPTION 'A different approver must approve the payroll run you created';
  END IF;

  SELECT count(*),
    COALESCE(sum(gross_salary), 0),
    COALESCE(sum(total_deductions), 0),
    COALESCE(sum(net_salary), 0)
  INTO v_count, v_gross, v_deductions, v_net
  FROM public.payroll_items
  WHERE payroll_run_id = v_run.id;
  IF v_count = 0 THEN RAISE EXCEPTION 'Payroll run has no employee pay lines'; END IF;

  IF EXISTS (
    SELECT 1
    FROM public.payroll_items pi
    JOIN public.staff s ON s.id = pi.staff_id
    WHERE pi.payroll_run_id = v_run.id
      AND s.business_id IS DISTINCT FROM v_run.business_id
  ) THEN
    RAISE EXCEPTION 'Payroll run contains employee lines from another business';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.payroll_items pi
    WHERE pi.payroll_run_id = v_run.id
    GROUP BY pi.staff_id
    HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION 'Payroll run contains duplicate employee pay lines';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.payroll_items pi
    WHERE pi.payroll_run_id = v_run.id
      AND (
        pi.basic_salary < 0 OR COALESCE(pi.allowances, 0) < 0
        OR COALESCE(pi.overtime, 0) < 0 OR COALESCE(pi.bonuses, 0) < 0
        OR pi.gross_salary < 0 OR COALESCE(pi.pension, 0) < 0
        OR COALESCE(pi.paye, 0) < 0 OR COALESCE(pi.nhf, 0) < 0
        OR COALESCE(pi.nsitf, 0) < 0 OR COALESCE(pi.other_deductions, 0) < 0
        OR pi.total_deductions < 0 OR pi.net_salary < 0
      )
  ) THEN
    RAISE EXCEPTION 'Payroll lines cannot contain negative pay or deduction values';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.payroll_items pi
    WHERE pi.payroll_run_id = v_run.id
      AND (
        pi.gross_salary IS NULL OR pi.total_deductions IS NULL OR pi.net_salary IS NULL
        OR abs(pi.gross_salary - (pi.basic_salary + COALESCE(pi.allowances,0) + COALESCE(pi.overtime,0) + COALESCE(pi.bonuses,0))) > 0.01
        OR abs(pi.total_deductions - (COALESCE(pi.pension,0) + COALESCE(pi.paye,0) + COALESCE(pi.nhf,0) + COALESCE(pi.nsitf,0) + COALESCE(pi.other_deductions,0))) > 0.01
        OR abs(pi.net_salary - (pi.gross_salary - pi.total_deductions)) > 0.01
      )
  ) THEN RAISE EXCEPTION 'One or more payroll lines do not reconcile'; END IF;

  IF v_run.total_gross IS NULL
    OR v_run.total_deductions IS NULL
    OR v_run.total_net IS NULL
    OR abs(v_run.total_gross - v_gross) > 0.01
    OR abs(v_run.total_deductions - v_deductions) > 0.01
    OR abs(v_run.total_net - v_net) > 0.01 THEN
    RAISE EXCEPTION 'Payroll run totals are missing or do not reconcile to employee pay lines';
  END IF;

  INSERT INTO public.payroll_run_actions
    (payroll_run_id, business_id, actor_id, previous_status, decision, created_at)
  VALUES (v_run.id, v_run.business_id, v_actor_id, v_run.status, 'approved', v_now);

  UPDATE public.payroll_runs
  SET status = 'approved', approved_by = v_actor_id
  WHERE id = v_run.id;

  RETURN QUERY SELECT v_run.id, 'approved'::TEXT, v_actor_id, v_now;
END;
$$;
REVOKE ALL ON FUNCTION public.approve_payroll_run(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.approve_payroll_run(UUID) TO authenticated;

-- Status and approver fields can only be changed by guarded workflows.

CREATE OR REPLACE FUNCTION public.create_payroll_run(
  p_business_id UUID,
  p_period_start DATE,
  p_period_end DATE
)
RETURNS TABLE (run_id UUID, status TEXT)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor_role TEXT;
  v_run_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  IF p_period_start IS NULL OR p_period_end IS NULL OR p_period_end < p_period_start THEN
    RAISE EXCEPTION 'Payroll period end must be on or after period start';
  END IF;
  SELECT s.role INTO v_actor_role
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;
  IF v_actor_role IS NULL THEN RAISE EXCEPTION 'Active membership in this payroll business is required'; END IF;
  IF COALESCE(v_actor_role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Only an owner, admin, or manager can create payroll runs';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(
    p_business_id::TEXT || ':' || p_period_start::TEXT || ':' || p_period_end::TEXT, 0
  ));
  IF EXISTS (
    SELECT 1 FROM public.payroll_runs pr
    WHERE pr.business_id = p_business_id
      AND pr.period_start = p_period_start
      AND pr.period_end = p_period_end
  ) THEN RAISE EXCEPTION 'A payroll run already exists for this exact period'; END IF;

  INSERT INTO public.payroll_runs (business_id, period_start, period_end, status)
  VALUES (p_business_id, p_period_start, p_period_end, 'draft')
  RETURNING id INTO v_run_id;
  RETURN QUERY SELECT v_run_id, 'draft'::TEXT;
END;
$$;
REVOKE ALL ON FUNCTION public.create_payroll_run(UUID, DATE, DATE) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_payroll_run(UUID, DATE, DATE) TO authenticated;
CREATE OR REPLACE FUNCTION public.delete_draft_payroll_run(p_run_id UUID)
RETURNS TABLE (run_id UUID, status TEXT)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_run public.payroll_runs%ROWTYPE;
  v_actor_role TEXT;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  SELECT * INTO v_run FROM public.payroll_runs WHERE id = p_run_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Payroll run not found'; END IF;

  SELECT s.role INTO v_actor_role
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_run.business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;
  IF COALESCE(v_actor_role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Only an owner, admin, or manager can delete a draft payroll run';
  END IF;
  IF v_run.status IS DISTINCT FROM 'draft' THEN
    RAISE EXCEPTION 'Only draft payroll runs can be deleted';
  END IF;

  DELETE FROM public.payroll_items WHERE payroll_run_id = v_run.id;
  DELETE FROM public.payroll_runs WHERE id = v_run.id AND status = 'draft';
  IF NOT FOUND THEN RAISE EXCEPTION 'Payroll run changed before deletion'; END IF;

  RETURN QUERY SELECT v_run.id, 'deleted'::TEXT;
END;
$$;

REVOKE ALL ON FUNCTION public.delete_draft_payroll_run(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_draft_payroll_run(UUID) TO authenticated;

REVOKE DELETE ON public.payroll_runs FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.payroll_items FROM PUBLIC, anon, authenticated;

