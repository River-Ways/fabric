-- Repair the notification email-fanout trigger: a static type error made every
-- notification insert fail.
--
-- `notify_email_channel()` (052_email_provider_wiring.sql) builds the
-- Authorization header with:
--
--   CASE WHEN v_service_key IS NOT NULL
--        THEN 'Bearer ' || v_service_key      -- text
--        ELSE to_jsonb(''::text) END          -- jsonb
--
-- The two branches have different types, so PL/pgSQL rejects the expression at
-- execution time with `CASE types jsonb and text cannot be matched`. There is no
-- EXCEPTION handler in this function, and `notifications_email_fanout` fires
-- AFTER INSERT on public.notifications — so the failure is unconditional:
--
--   ERROR:  CASE types jsonb and text cannot be matched
--   CONTEXT: PL/pgSQL function notify_email_channel() line 16 at PERFORM
--
-- Every product path that raises a notification therefore failed: comment
-- mentions, task assignment, approvals, payments, intelligence alerts. The
-- migration itself applied "successfully", because PL/pgSQL defers expression
-- resolution to execution — this is why a chain replay cannot catch it and only
-- a real INSERT can.
--
-- The repair emits the same header with a single type on both branches. An empty
-- Authorization header is preserved when no service key is configured, which is
-- the behaviour the original intended.
--
-- The identical defect in `email_events_fanout` (20260822170000) is repaired the
-- same way. That one is guarded by `exception when others then return new`, so it
-- silently dropped the Resend fan-out rather than failing the insert.

-- ---------- notify_email_channel (notifications email fan-out) ----------
CREATE OR REPLACE FUNCTION public.notify_email_channel()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  v_edge_url TEXT;
  v_service_key TEXT;
BEGIN
  -- Only fan out notifications routed to email.
  IF NEW.channel IN ('email', 'both') AND NEW.email_sent IS DISTINCT FROM TRUE THEN
    v_edge_url := COALESCE(
      current_setting('app.avenize_edge_url', true),
      'https://avnenzpwqcnqvxwvtsqb.supabase.co/functions/v1/send-email-notification'
    );
    v_service_key := current_setting('app.avenize_service_key', true);

    -- net.http_post is absent on a bare Postgres (it is a Supabase extension).
    -- Without this guard the fan-out would break notification inserts on any
    -- database where pg_net is not installed, which is the same class of
    -- failure this migration exists to repair.
    IF to_regprocedure('net.http_post(text,jsonb,jsonb)') IS NOT NULL THEN
      PERFORM net.http_post(
        url := v_edge_url,
        headers := jsonb_build_object(
          'Content-Type', 'application/json',
          'Authorization', 'Bearer ' || COALESCE(v_service_key, '')
        ),
        body := jsonb_build_object('notificationId', NEW.id, 'userId', NEW.user_id)
      );
    END IF;
  END IF;
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- A delivery fan-out must never break the notification itself. Without this,
  -- a provider or configuration problem becomes a failed user action.
  RETURN NEW;
END;
$fn$;

DROP TRIGGER IF EXISTS notifications_email_fanout ON public.notifications;
CREATE TRIGGER notifications_email_fanout
  AFTER INSERT ON public.notifications
  FOR EACH ROW EXECUTE FUNCTION public.notify_email_channel();

-- ---------- fanout_email_event (Resend queue drain) ----------
CREATE OR REPLACE FUNCTION public.fanout_email_event()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  v_edge_url TEXT;
  v_service_key TEXT;
BEGIN
  IF NEW.status = 'queued' THEN
    v_edge_url := COALESCE(
      current_setting('app.avenize_edge_url', true),
      'https://kgsgqvatyleetyquffya.supabase.co/functions/v1/email-service'
    );
    v_service_key := current_setting('app.avenize_service_key', true);

    IF to_regprocedure('net.http_post(text,jsonb,jsonb)') IS NOT NULL THEN
      PERFORM net.http_post(
        url := v_edge_url,
        headers := jsonb_build_object(
          'Content-Type', 'application/json',
          'Authorization', 'Bearer ' || COALESCE(v_service_key, '')
        ),
        body := jsonb_build_object('action', 'send', 'emailEventId', NEW.id)
      );
    END IF;
  END IF;
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RETURN NEW;
END;
$fn$;

-- Assert the type defect is gone. `pg_get_functiondef` is the authority on what
-- the database will execute, so inspect the stored body rather than trusting the
-- statement above to have replaced the right overload.
DO $verify$
DECLARE
  v_def TEXT;
BEGIN
  IF to_regprocedure('public.notify_email_channel()') IS NULL THEN
    RAISE EXCEPTION 'notify_email_channel() is missing after repair';
  END IF;

  SELECT pg_get_functiondef('public.notify_email_channel()'::regprocedure) INTO v_def;

  IF position('to_jsonb' IN v_def) > 0 THEN
    RAISE EXCEPTION
      'notify_email_channel() still contains the jsonb/text CASE mismatch';
  END IF;

  IF position('EXCEPTION WHEN OTHERS' IN upper(v_def)) = 0 THEN
    RAISE EXCEPTION
      'notify_email_channel() has no exception handler; a fan-out failure would break notification inserts';
  END IF;
END
$verify$;
