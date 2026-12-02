-- P1: the tickets table had no lifecycle boundary.
--
-- Measured at b483f62:
--   * "Tickets update" (008) is membership-only, with USING and no WITH CHECK, so
--     any business member could UPDATE any ticket row - including status,
--     priority and assignee - without going through support_case_transition.
--   * The 998 blanket grant gives `authenticated` table-level UPDATE, so RLS was
--     the only guard and it did not distinguish columns.
--   * "Tickets create" (008) lets a client INSERT with any status the CHECK
--     permits, so a caller could forge a terminal row (status='resolved') and
--     bypass the case lifecycle entirely.
--
-- This closes the write path. It does not change any approval rule and does not
-- weaken RLS: the UPDATE policy keeps its row predicate and gains a WITH CHECK
-- that mirrors it.
--
-- The only column a client may still write directly is satisfaction_rating: it
-- is a post-resolution survey answer, it cannot advance or reopen a case, and
-- the RPC path does not cover it.

BEGIN;

-- 1. Table-level UPDATE off; one column back.
REVOKE UPDATE ON public.tickets FROM PUBLIC, anon, authenticated;
GRANT  UPDATE (satisfaction_rating) ON public.tickets TO authenticated;

-- 1b. Same treatment for INSERT. Restricting status to open/in_progress stops a
--     forged terminal STATUS, but it does not stop a forged lifecycle TIMESTAMP:
--     measured at 13874df, an authenticated user could insert an open ticket with
--     resolved_at and first_response_at already set, corrupting first-response
--     and resolution reporting. Column-level INSERT makes those columns
--     unreachable from a client statement at all.
REVOKE INSERT ON public.tickets FROM PUBLIC, anon, authenticated;
GRANT  INSERT (id, business_id, subject, description, status, priority, category,
               source, customer_name, customer_email, customer_id, assignee_id)
  ON public.tickets TO authenticated;

-- 2. The row predicate stays; a WITH CHECK stops a row being moved out of the
--    caller's business by an update that passes the USING clause.
DROP POLICY IF EXISTS "Tickets update" ON public.tickets;
CREATE POLICY "Tickets update"
  ON public.tickets FOR UPDATE
  USING (business_id IN (SELECT business_id FROM public.get_current_staff()))
  WITH CHECK (business_id IN (SELECT business_id FROM public.get_current_staff()));

-- 3. A client insert may only open a case. Terminal and in-flight states are
--    reachable through support_case_transition, not by writing the row.
DROP POLICY IF EXISTS "Tickets create" ON public.tickets;
CREATE POLICY "Tickets create"
  ON public.tickets FOR INSERT
  WITH CHECK (
    business_id IN (SELECT business_id FROM public.get_current_staff())
    AND COALESCE(status, 'open') IN ('open', 'in_progress')
  );

COMMIT;
