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


-- Prevent API clients from bypassing the outcome and customer-update closure.
-- Existing completed rows are left untouched; this applies to new transitions
-- into the done state.
CREATE OR REPLACE FUNCTION public.enforce_customer_success_action_completion()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_validate_completion BOOLEAN := false;
  v_actor public.staff%ROWTYPE;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.owner_id IS NULL OR NEW.due_at IS NULL THEN
      RAISE EXCEPTION 'New customer success actions require an accountable owner and due date'
        USING ERRCODE = '23514';
    END IF;
  ELSE
    IF (NEW.status IS DISTINCT FROM OLD.status
        OR NEW.owner_id IS DISTINCT FROM OLD.owner_id
        OR NEW.due_at IS DISTINCT FROM OLD.due_at)
       AND NEW.status IN ('open','in_progress')
       AND (NEW.owner_id IS NULL OR NEW.due_at IS NULL) THEN
      RAISE EXCEPTION 'Open customer success actions require an accountable owner and due date'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    IF OLD.status = 'done' THEN
      IF NEW.status IS DISTINCT FROM 'done'
         OR NEW.owner_id IS DISTINCT FROM OLD.owner_id
         OR NEW.due_at IS DISTINCT FROM OLD.due_at
         OR NEW.completed_at IS DISTINCT FROM OLD.completed_at
         OR NEW.completed_by IS DISTINCT FROM OLD.completed_by
         OR NEW.completion_note IS DISTINCT FROM OLD.completion_note
         OR NEW.customer_update_status IS DISTINCT FROM OLD.customer_update_status
         OR NEW.customer_updated_at IS DISTINCT FROM OLD.customer_updated_at
         OR NEW.customer_update_channel IS DISTINCT FROM OLD.customer_update_channel THEN
        RAISE EXCEPTION 'Completed customer success evidence is immutable; create a new follow-up for additional work'
          USING ERRCODE = '23514';
      END IF;
    END IF;
  END IF;

  IF NEW.status = 'done' THEN
    IF TG_OP = 'INSERT' THEN
      v_validate_completion := true;
    ELSE
      v_validate_completion := OLD.status IS DISTINCT FROM 'done'
        OR NEW.owner_id IS DISTINCT FROM OLD.owner_id
        OR NEW.due_at IS DISTINCT FROM OLD.due_at
        OR NEW.completed_at IS DISTINCT FROM OLD.completed_at
        OR NEW.completed_by IS DISTINCT FROM OLD.completed_by
        OR NEW.completion_note IS DISTINCT FROM OLD.completion_note
        OR NEW.customer_update_status IS DISTINCT FROM OLD.customer_update_status
        OR NEW.customer_updated_at IS DISTINCT FROM OLD.customer_updated_at
        OR NEW.customer_update_channel IS DISTINCT FROM OLD.customer_update_channel;
    END IF;
  END IF;

  IF v_validate_completion THEN
    IF NEW.owner_id IS NULL OR NEW.due_at IS NULL
       OR NULLIF(BTRIM(NEW.completion_note), '') IS NULL
       OR NEW.customer_update_status IS NULL THEN
      RAISE EXCEPTION 'Customer success action completion requires an owner, outcome and customer-update decision'
        USING ERRCODE = '23514';
    END IF;

    SELECT * INTO v_actor
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = NEW.business_id
      AND COALESCE(s.is_active, s.active, true) = true
    LIMIT 1;

    IF v_actor.id IS NULL OR NEW.completed_by IS DISTINCT FROM v_actor.id THEN
      RAISE EXCEPTION 'Completion must be attributed to the active staff member performing the action'
        USING ERRCODE = '42501';
    END IF;

    -- Completion and customer-update timestamps are attestations recorded by
    -- the database, not client-supplied dates.
    NEW.completed_by := v_actor.id;
    NEW.completed_at := now();

    IF NEW.customer_update_status = 'updated' THEN
      IF NEW.customer_update_channel IS NULL THEN
        RAISE EXCEPTION 'A recorded customer update requires a channel'
          USING ERRCODE = '23514';
      END IF;
      NEW.customer_updated_at := now();
    ELSE
      NEW.customer_updated_at := NULL;
      NEW.customer_update_channel := NULL;
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS enforce_customer_success_action_completion_trg
  ON public.customer_success_actions;
CREATE TRIGGER enforce_customer_success_action_completion_trg
  BEFORE INSERT OR UPDATE ON public.customer_success_actions
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_customer_success_action_completion();
