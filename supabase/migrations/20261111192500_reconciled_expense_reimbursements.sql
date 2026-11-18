-- Record a manually reconciled reimbursement with immutable evidence metadata.
-- This records a finance attestation; it does not independently verify a bank transfer.

CREATE TABLE IF NOT EXISTS public.expense_reimbursements (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  claim_id UUID NOT NULL UNIQUE REFERENCES public.expense_claims(id) ON DELETE RESTRICT,
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE RESTRICT,
  claimant_staff_id UUID NOT NULL REFERENCES public.staff(id) ON DELETE RESTRICT,
  recorded_by UUID NOT NULL REFERENCES public.staff(id) ON DELETE RESTRICT,
  payment_reference TEXT NOT NULL,
  paid_amount NUMERIC(15,2) NOT NULL CHECK (paid_amount > 0),
  currency TEXT NOT NULL CHECK (currency ~ '^[A-Z]{3}$'),
  payment_date DATE NOT NULL,
  evidence_url TEXT NOT NULL CHECK (evidence_url ~* '^https://[^[:space:]]+$'),
  reconciliation_note TEXT,
  recorded_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT expense_reimbursements_reference_length CHECK (length(btrim(payment_reference)) BETWEEN 3 AND 120),
  CONSTRAINT expense_reimbursements_evidence_length CHECK (length(evidence_url) <= 2048),
  CONSTRAINT expense_reimbursements_note_length CHECK (reconciliation_note IS NULL OR length(reconciliation_note) <= 1000)
);

CREATE UNIQUE INDEX IF NOT EXISTS expense_reimbursements_business_reference_uq
  ON public.expense_reimbursements(business_id, lower(payment_reference));
CREATE INDEX IF NOT EXISTS expense_reimbursements_business_recorded
  ON public.expense_reimbursements(business_id, recorded_at DESC);

ALTER TABLE public.expense_reimbursements ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS expense_reimbursements_select_active_member ON public.expense_reimbursements;
-- Payment references and bank-evidence links are finance-sensitive. Expose
-- them only to finance approvers and the employee who owns the specific claim.
CREATE POLICY expense_reimbursements_select_authorized
  ON public.expense_reimbursements FOR SELECT
  USING (EXISTS (
    SELECT 1
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = expense_reimbursements.business_id
      AND COALESCE(s.active, true) = true
      AND COALESCE(s.is_active, true) = true
      AND (
        s.role IN ('owner', 'admin', 'manager')
        OR expense_reimbursements.claimant_staff_id = s.id
      )
  ));
REVOKE ALL ON public.expense_reimbursements FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.expense_reimbursements TO authenticated;

CREATE OR REPLACE FUNCTION public.record_expense_reimbursement(
  p_claim_id UUID,
  p_payment_reference TEXT,
  p_paid_amount NUMERIC,
  p_currency TEXT,
  p_payment_date DATE,
  p_evidence_url TEXT,
  p_reconciliation_note TEXT DEFAULT NULL
)
RETURNS TABLE (claim_id UUID, reimbursement_id UUID, status TEXT, recorded_at TIMESTAMPTZ)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_claim public.expense_claims%ROWTYPE;
  v_actor_id UUID;
  v_actor_role TEXT;
  v_reference TEXT := NULLIF(BTRIM(COALESCE(p_payment_reference, '')), '');
  v_currency TEXT := upper(BTRIM(COALESCE(p_currency, '')));
  v_evidence TEXT := BTRIM(COALESCE(p_evidence_url, ''));
  v_note TEXT := NULLIF(BTRIM(COALESCE(p_reconciliation_note, '')), '');
  v_reimbursement_id UUID;
  v_recorded_at TIMESTAMPTZ := now();
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  IF v_reference IS NULL OR length(v_reference) NOT BETWEEN 3 AND 120 THEN
    RAISE EXCEPTION 'Payment reference must contain 3 to 120 characters';
  END IF;
  IF p_paid_amount IS NULL OR p_paid_amount <= 0 THEN RAISE EXCEPTION 'Paid amount must be greater than zero'; END IF;
  IF v_currency !~ '^[A-Z]{3}$' THEN RAISE EXCEPTION 'Currency must be a three-letter code'; END IF;
  IF p_payment_date IS NULL OR p_payment_date > CURRENT_DATE THEN RAISE EXCEPTION 'Payment date is required and cannot be in the future'; END IF;
  IF v_evidence !~* '^https://[^[:space:]]+$' OR length(v_evidence) > 2048 THEN
    RAISE EXCEPTION 'Payment evidence must be a valid HTTPS link';
  END IF;
  IF v_note IS NOT NULL AND length(v_note) > 1000 THEN RAISE EXCEPTION 'Reconciliation note cannot exceed 1000 characters'; END IF;

  SELECT ec.* INTO v_claim
  FROM public.expense_claims ec
  WHERE ec.id = p_claim_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Expense claim not found'; END IF;
  IF v_claim.status <> 'approved' THEN
    RAISE EXCEPTION 'Only approved claims can be recorded as reimbursed';
  END IF;
  IF round(p_paid_amount, 2) <> round(v_claim.amount, 2) THEN
    RAISE EXCEPTION 'Paid amount must exactly match the approved claim amount';
  END IF;
  IF upper(COALESCE(v_claim.currency, '')) <> v_currency THEN
    RAISE EXCEPTION 'Payment currency must match the approved claim currency';
  END IF;

  SELECT s.id, s.role INTO v_actor_id, v_actor_role
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_claim.business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;
  IF v_actor_id IS NULL THEN RAISE EXCEPTION 'You are not an active member of this business'; END IF;
  IF COALESCE(v_actor_role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Only an owner, admin, or manager can reconcile reimbursements';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.staff claimant
    WHERE claimant.id = v_claim.staff_id AND claimant.user_id = auth.uid()
  ) THEN
    RAISE EXCEPTION 'You cannot reconcile your own expense claim';
  END IF;

  -- Serialize reuse of the same external reference within this business.
  PERFORM pg_advisory_xact_lock(hashtext(v_claim.business_id::TEXT), hashtext(lower(v_reference)));
  IF EXISTS (
    SELECT 1 FROM public.expense_reimbursements er
    WHERE er.business_id = v_claim.business_id
      AND lower(er.payment_reference) = lower(v_reference)
  ) THEN
    RAISE EXCEPTION 'This payment reference has already been recorded for this business';
  END IF;

  INSERT INTO public.expense_reimbursements (
    claim_id, business_id, claimant_staff_id, recorded_by, payment_reference,
    paid_amount, currency, payment_date, evidence_url, reconciliation_note, recorded_at
  ) VALUES (
    v_claim.id, v_claim.business_id, v_claim.staff_id, v_actor_id, v_reference,
    round(p_paid_amount, 2), v_currency, p_payment_date, v_evidence, v_note, v_recorded_at
  ) RETURNING id INTO v_reimbursement_id;

  UPDATE public.expense_claims
  SET status = 'reimbursed',
      reimbursed_at = v_recorded_at,
      reimbursed_by = v_actor_id,
      payment_reference = v_reference
  WHERE id = v_claim.id;

  RETURN QUERY SELECT v_claim.id, v_reimbursement_id, 'reimbursed'::TEXT, v_recorded_at;
END;
$$;

REVOKE ALL ON FUNCTION public.record_expense_reimbursement(UUID, TEXT, NUMERIC, TEXT, DATE, TEXT, TEXT)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_expense_reimbursement(UUID, TEXT, NUMERIC, TEXT, DATE, TEXT, TEXT)
  TO authenticated;

-- Prevent clients from editing or deleting the reconciliation ledger.
REVOKE INSERT, UPDATE, DELETE ON public.expense_reimbursements FROM PUBLIC, anon, authenticated;
