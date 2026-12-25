-- Payroll is a sensitive financial record set. The original infrastructure
-- migration created a broad FOR ALL policy after its owner-only SELECT policy;
-- PostgreSQL permissive policies OR together, so that later policy reopened
-- payroll writes to every business member. Remove it and enforce the RBAC
-- contract at the database boundary.
DROP POLICY IF EXISTS "Staff can access payroll" ON public.payroll_runs;
DROP POLICY IF EXISTS "payroll_items business write" ON public.payroll_items;
-- A duplicate-numbered sibling migration also created a separate payroll_entries
-- table with its own broad business-member policy. Close that path as well.
DROP POLICY IF EXISTS "Staff can access payroll entries" ON public.payroll_entries;

DROP POLICY IF EXISTS "Payroll managers can manage runs" ON public.payroll_runs;
CREATE POLICY "Payroll managers can manage runs"
  ON public.payroll_runs FOR ALL
  USING (
    business_id IN (
      SELECT cs.business_id
      FROM public.get_current_staff() cs
      WHERE cs.role IN ('owner', 'admin')
    )
  )
  WITH CHECK (
    business_id IN (
      SELECT cs.business_id
      FROM public.get_current_staff() cs
      WHERE cs.role IN ('owner', 'admin')
    )
  );

DROP POLICY IF EXISTS "Payroll managers can manage entries" ON public.payroll_entries;
CREATE POLICY "Payroll managers can manage entries"
  ON public.payroll_entries FOR ALL
  USING (
    payroll_run_id IN (
      SELECT pr.id
      FROM public.payroll_runs pr
      WHERE pr.business_id IN (
        SELECT cs.business_id
        FROM public.get_current_staff() cs
        WHERE cs.role IN ('owner', 'admin')
      )
    )
  )
  WITH CHECK (
    payroll_run_id IN (
      SELECT pr.id
      FROM public.payroll_runs pr
      WHERE pr.business_id IN (
        SELECT cs.business_id
        FROM public.get_current_staff() cs
        WHERE cs.role IN ('owner', 'admin')
      )
    )
  );

DROP POLICY IF EXISTS "Payroll managers can manage items" ON public.payroll_items;
CREATE POLICY "Payroll managers can manage items"
  ON public.payroll_items FOR ALL
  USING (
    payroll_run_id IN (
      SELECT pr.id
      FROM public.payroll_runs pr
      WHERE pr.business_id IN (
        SELECT cs.business_id
        FROM public.get_current_staff() cs
        WHERE cs.role IN ('owner', 'admin')
      )
    )
  )
  WITH CHECK (
    payroll_run_id IN (
      SELECT pr.id
      FROM public.payroll_runs pr
      WHERE pr.business_id IN (
        SELECT cs.business_id
        FROM public.get_current_staff() cs
        WHERE cs.role IN ('owner', 'admin')
      )
    )
  );
