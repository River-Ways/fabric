-- Expense rejection reasons are part of the approval audit trail.
-- The UI already asks an approver for a reason; persist it rather than discarding it.
ALTER TABLE public.expense_claims
  ADD COLUMN IF NOT EXISTS rejection_reason text;

COMMENT ON COLUMN public.expense_claims.rejection_reason IS
  'Reason supplied by an approver when rejecting an expense claim.';
