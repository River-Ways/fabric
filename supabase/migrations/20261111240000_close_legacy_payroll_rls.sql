-- Remove legacy business-wide payroll policies. The earlier finance-only
-- policies are permissive alongside these legacy policies, so leaving the
-- broad FOR ALL policy in place would expose salary data and permit direct
-- payroll mutations to every active business member.

DROP POLICY IF EXISTS "Staff can access payroll" ON public.payroll_runs;
DROP POLICY IF EXISTS "Staff can access payroll entries" ON public.payroll_entries;

REVOKE INSERT, UPDATE, DELETE ON public.payroll_runs FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.payroll_runs TO authenticated;

-- payroll_entries is an unused legacy table; the product uses payroll_items.
-- Fail closed rather than expose a second salary ledger with a business-wide
-- read policy or an unguarded write surface.
REVOKE ALL ON public.payroll_entries FROM PUBLIC, anon, authenticated;
