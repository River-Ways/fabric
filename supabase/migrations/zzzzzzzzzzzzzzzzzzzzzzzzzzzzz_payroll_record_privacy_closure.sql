-- payroll_records is the employee payslip ledger. The 046 business-wide
-- FOR ALL policy exposed every employee's salary to every business member and
-- allowed direct writes. Keep own published payslips and finance visibility only.

ALTER TABLE public.payroll_records ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "payroll_business_all" ON public.payroll_records;
DROP POLICY IF EXISTS payroll_records_select_finance_or_owner ON public.payroll_records;

CREATE OR REPLACE FUNCTION public.can_read_payroll_record(
  p_business_id UUID,
  p_staff_id UUID,
  p_status TEXT
)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
  SELECT
    EXISTS (
      SELECT 1
      FROM public.staff finance_actor
      WHERE finance_actor.user_id = auth.uid()
        AND finance_actor.business_id = p_business_id
        AND finance_actor.role IN ('owner', 'admin', 'manager')
        AND COALESCE(finance_actor.active, TRUE) = TRUE
        AND COALESCE(finance_actor.is_active, TRUE) = TRUE
    )
    OR (
      p_status IN ('approved', 'paid')
      AND EXISTS (
        SELECT 1
        FROM public.staff payslip_owner
        WHERE payslip_owner.id = p_staff_id
          AND payslip_owner.business_id = p_business_id
          AND payslip_owner.user_id = auth.uid()
      )
    );
$$;

REVOKE ALL ON FUNCTION public.can_read_payroll_record(UUID, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_read_payroll_record(UUID, UUID, TEXT) TO authenticated;

CREATE POLICY payroll_records_select_owner_or_finance
  ON public.payroll_records FOR SELECT
  USING (public.can_read_payroll_record(business_id, staff_id, status));

REVOKE INSERT, UPDATE, DELETE ON public.payroll_records FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.payroll_records TO authenticated;
