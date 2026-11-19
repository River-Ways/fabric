-- Require a clear reason when a recipient declines a handoff.
-- Keep the reason on the canonical handoff row so the sender can act on it.

ALTER TABLE public.handoffs
  ADD COLUMN IF NOT EXISTS decline_reason TEXT;

ALTER TABLE public.handoffs
  DROP CONSTRAINT IF EXISTS handoffs_decline_reason_length_check;

ALTER TABLE public.handoffs
  ADD CONSTRAINT handoffs_decline_reason_length_check
  CHECK (decline_reason IS NULL OR char_length(decline_reason) <= 1000);

CREATE OR REPLACE FUNCTION public.guard_handoff_decline_reason()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $fn$
BEGIN
  IF NEW.status = 'declined'
     AND NEW.status IS DISTINCT FROM OLD.status
     AND char_length(BTRIM(COALESCE(NEW.decline_reason, ''))) < 10 THEN
    RAISE EXCEPTION 'A decline reason of at least 10 characters is required.';
  END IF;

  IF NEW.status = 'declined'
     AND NEW.status IS DISTINCT FROM OLD.status
     AND char_length(BTRIM(NEW.decline_reason)) > 1000 THEN
    RAISE EXCEPTION 'The decline reason cannot exceed 1000 characters.';
  END IF;

  RETURN NEW;
END;
$fn$;

REVOKE ALL ON FUNCTION public.guard_handoff_decline_reason() FROM PUBLIC;

DROP TRIGGER IF EXISTS trg_handoff_decline_reason ON public.handoffs;
CREATE TRIGGER trg_handoff_decline_reason
  BEFORE UPDATE OF status ON public.handoffs
  FOR EACH ROW
  EXECUTE FUNCTION public.guard_handoff_decline_reason();

COMMENT ON COLUMN public.handoffs.decline_reason IS
  'Required explanation when a recipient declines a handoff; visible to handoff participants.';
