-- Add an explicit in-flight state so email delivery is claimed atomically.
-- Without this state, concurrent trigger/campaign invocations can both observe
-- "queued" and send duplicate messages through the privileged email service.
ALTER TABLE public.email_events
  DROP CONSTRAINT IF EXISTS email_events_status_check;

ALTER TABLE public.email_events
  ADD CONSTRAINT email_events_status_check
  CHECK (status IN ('queued','processing','sent','delivered','opened','bounced','complained','failed','cancelled'));

CREATE INDEX IF NOT EXISTS email_events_processing_idx
  ON public.email_events (updated_at)
  WHERE status = 'processing';
