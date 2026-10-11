-- Add an explicit in-flight state so email delivery is claimed atomically.
-- Without this state, concurrent trigger/campaign invocations can both observe
-- "queued" and send duplicate messages through the privileged email service.
ALTER TABLE public.email_events
  DROP CONSTRAINT IF EXISTS email_events_status_check;

ALTER TABLE public.email_events
  ADD CONSTRAINT email_events_status_check
  CHECK (status IN ('queued','processing','sent','delivered','opened','bounced','complained','failed','cancelled'));

-- The pre-existing email_events table did not have updated_at, although
-- recovery logic orders and filters in-flight events by that timestamp.
ALTER TABLE public.email_events
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

CREATE OR REPLACE FUNCTION public.touch_email_events_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
BEGIN
  NEW.updated_at := pg_catalog.now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_email_events_touch_updated_at ON public.email_events;
CREATE TRIGGER trg_email_events_touch_updated_at
  BEFORE UPDATE ON public.email_events
  FOR EACH ROW
  EXECUTE FUNCTION public.touch_email_events_updated_at();

CREATE INDEX IF NOT EXISTS email_events_processing_idx
  ON public.email_events (updated_at)
  WHERE status = 'processing';

-- The marketing sender writes queued/failed delivery rows. The original
-- email_sends constraint allowed neither, so every campaign enqueue failed.
ALTER TABLE public.email_sends
  DROP CONSTRAINT IF EXISTS email_sends_status_check;

ALTER TABLE public.email_sends
  ADD CONSTRAINT email_sends_status_check
  CHECK (status IN ('pending','queued','sent','delivered','opened','clicked','bounced','unsubscribed','spam','failed'));

-- Reconcile campaign totals from the per-recipient ledger after immediate or
-- recovered delivery. Missing rows count as failures instead of false success.
CREATE OR REPLACE FUNCTION public.reconcile_email_campaign(p_campaign_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_contact_count integer;
  v_sent integer;
  v_failed integer;
  v_pending integer;
  v_missing integer;
  v_final_status text;
  v_business_id uuid;
BEGIN
  SELECT c.business_id, COALESCE(c.contact_count, 0)
    INTO v_business_id, v_contact_count
    FROM public.email_campaigns c
   WHERE c.id = p_campaign_id
   LIMIT 1;

  IF v_business_id IS NULL THEN
    RETURN jsonb_build_object('status', 'missing', 'sent', 0, 'failed', 0, 'pending', 0);
  END IF;

  SELECT
    count(*) FILTER (WHERE s.status IN ('sent','delivered','opened','clicked'))::integer,
    count(*) FILTER (WHERE s.status IN ('failed','bounced','spam','unsubscribed'))::integer,
    count(*) FILTER (WHERE s.status IN ('pending','queued'))::integer
  INTO v_sent, v_failed, v_pending
  FROM public.email_sends s
  WHERE s.campaign_id = p_campaign_id;

  v_sent := COALESCE(v_sent, 0);
  v_failed := COALESCE(v_failed, 0);
  v_pending := COALESCE(v_pending, 0);
  v_missing := GREATEST(0, v_contact_count - v_sent - v_failed - v_pending);
  v_failed := v_failed + v_missing;

  v_final_status := CASE
    WHEN v_pending > 0 THEN 'sending'
    WHEN v_failed > 0 THEN 'paused'
    ELSE 'sent'
  END;

  UPDATE public.email_campaigns
     SET sent_count = v_sent,
         status = v_final_status,
         sent_at = CASE WHEN v_final_status = 'sent' THEN COALESCE(sent_at, now()) ELSE NULL END,
         updated_at = now()
   WHERE id = p_campaign_id
     AND status IN ('sending','paused');

  RETURN jsonb_build_object(
    'campaignId', p_campaign_id,
    'status', v_final_status,
    'sent', v_sent,
    'failed', v_failed,
    'pending', v_pending
  );
END;
$$;

REVOKE ALL ON FUNCTION public.reconcile_email_campaign(uuid) FROM PUBLIC;
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.reconcile_email_campaign(uuid) FROM anon';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.reconcile_email_campaign(uuid) FROM authenticated';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.reconcile_email_campaign(uuid) TO service_role';
  END IF;
END $$;
