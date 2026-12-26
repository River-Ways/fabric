-- Extend the canonical customer-success action record with accountable closure.
-- Existing actions remain valid; new UI completions capture outcome and whether
-- the customer was actually updated (staff attestation, not delivery proof).

ALTER TABLE public.customer_success_actions
  ADD COLUMN IF NOT EXISTS completion_note TEXT,
  ADD COLUMN IF NOT EXISTS completed_by UUID REFERENCES public.staff(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS customer_update_status TEXT,
  ADD COLUMN IF NOT EXISTS customer_updated_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS customer_update_channel TEXT;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'customer_success_actions_customer_update_status_check'
      AND conrelid = 'public.customer_success_actions'::regclass
  ) THEN
    ALTER TABLE public.customer_success_actions
      ADD CONSTRAINT customer_success_actions_customer_update_status_check
      CHECK (customer_update_status IS NULL OR customer_update_status IN ('updated','not_required'));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'customer_success_actions_customer_update_channel_check'
      AND conrelid = 'public.customer_success_actions'::regclass
  ) THEN
    ALTER TABLE public.customer_success_actions
      ADD CONSTRAINT customer_success_actions_customer_update_channel_check
      CHECK (customer_update_channel IS NULL OR customer_update_channel IN ('email','phone','in_person','whatsapp','in_app','other'));
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_customer_success_actions_owner_due
  ON public.customer_success_actions (business_id, owner_id, due_at)
  WHERE status IN ('open','in_progress');

COMMENT ON COLUMN public.customer_success_actions.completion_note IS
  'Outcome recorded by the staff member who completed the customer-success action.';
COMMENT ON COLUMN public.customer_success_actions.completed_by IS
  'Staff member who marked the customer-success action complete.';
COMMENT ON COLUMN public.customer_success_actions.customer_update_status IS
  'Staff attestation: updated means the customer was contacted; not_required means no customer communication was needed. This is not delivery-provider proof.';
COMMENT ON COLUMN public.customer_success_actions.customer_updated_at IS
  'Timestamp recorded when staff attest that the customer was updated.';
COMMENT ON COLUMN public.customer_success_actions.customer_update_channel IS
  'Staff-recorded channel used to update the customer.';
