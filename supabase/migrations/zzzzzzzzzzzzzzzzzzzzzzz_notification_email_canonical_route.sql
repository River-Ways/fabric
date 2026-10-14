-- Route notification email through the ONE transactional email service.
--
-- DEFECT (verified live, not inferred): `notify_email_channel()` — the
-- `notifications_email_fanout` AFTER INSERT trigger installed by
-- 052_email_provider_wiring.sql and re-declared by
-- 20261008201000_notification_fanout_type_repair.sql — POSTs to
--
--   https://avnenzpwqcnqvxwvtsqb.supabase.co/functions/v1/send-email-notification
--
-- Both halves of that address are dead:
--   * the project ref `avnenzpwqcnqvxwvtsqb` has NO DNS record (project deleted);
--   * the edge function `send-email-notification` was deleted from the repo in
--     a5736ff4 and returns 404 on the live project.
--
-- `notifications.channel` defaults to `'both'` (036_notifications_system.sql), so
-- this fires for essentially every notification the product raises — comment
-- mentions, task assignment, approvals, payments, intelligence alerts. The call
-- is wrapped in `EXCEPTION WHEN OTHERS THEN RETURN NEW` and `net.http_post` is
-- fire-and-forget, so nothing surfaced: email-channel notifications were
-- silently discarded while the in-app bell still worked.
--
-- The canonical rail already exists (docs/domains/NOTIFICATIONS.md: "email_events
-- (transactional email ledger — the email rail of notifications)"; APIs:
-- "queue_email RPC; email-service edge fn"). This migration deletes the
-- parallel HTTP fan-out and composes on that rail, exactly as the payment and
-- subscription lifecycle triggers already do:
--
--   notification insert -> queue_email -> email_events (queued)
--     -> email_events_fanout -> email-service -> Resend -> ledger status
--
-- No hardcoded host or edge-function name remains, so a project or function
-- rename can no longer silently break delivery. Recipient resolution and the
-- email preference are resolved server-side; an unknown placeholder is never
-- fabricated (the renderer emits empty string for a missing key).

-- ---------------------------------------------------------------------------
-- 1. A template for generic notification email.
--    The ledger requires a template key that exists and is active, otherwise
--    queue_email returns NULL by design. Notification titles/messages are data,
--    so the placeholders carry them.
-- ---------------------------------------------------------------------------
INSERT INTO public.transactional_email_templates (key, subject, body_html, body_text, category)
VALUES (
  'notification_alert',
  '{{title}}',
  '<h2>{{title}}</h2><p>{{message}}</p>{{#action_url}}<p><a href="{{action_url}}">{{action_text}}</a></p>{{/action_url}}<p style="color:#5F6368;font-size:12px">You are receiving this because email notifications are enabled for your Avenize account.</p>',
  E'{{title}}\n\n{{message}}\n{{#action_url}}\n{{action_text}}: {{action_url}}\n{{/action_url}}',
  'transactional'
)
ON CONFLICT (key) DO NOTHING;

-- ---------------------------------------------------------------------------
-- 2. Replace the dead HTTP fan-out with the canonical queue.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.notify_email_channel()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  v_recipient TEXT;
  v_action    TEXT;
  v_pref_ok   BOOLEAN := TRUE;
BEGIN
  -- Only notifications routed to email, and not already handled.
  IF NEW.channel NOT IN ('email', 'both') OR NEW.email_sent IS TRUE THEN
    RETURN NEW;
  END IF;

  -- Idempotency: if this notification is already in the email ledger, do not
  -- queue a second message. Guards a re-fire from any future insert path.
  IF EXISTS (
    SELECT 1 FROM public.email_events e
     WHERE e.payload->>'notification_id' = NEW.id::text
  ) THEN
    RETURN NEW;
  END IF;

  -- Recipient: prefer the staff row's address (the business-visible one), then
  -- the auth identity. Both are read under SECURITY DEFINER because the trigger
  -- may fire from a service-role or cron context where RLS would hide them.
  IF NEW.staff_id IS NOT NULL THEN
    SELECT NULLIF(btrim(s.email), '') INTO v_recipient
      FROM public.staff s
     WHERE s.id = NEW.staff_id;
  END IF;
  IF v_recipient IS NULL AND NEW.user_id IS NOT NULL THEN
    SELECT NULLIF(btrim(u.email), '') INTO v_recipient
      FROM auth.users u
     WHERE u.id = NEW.user_id;
  END IF;

  -- No address yet: leave email_sent FALSE so the row stays eligible rather
  -- than recording a delivery that never happened.
  IF v_recipient IS NULL THEN
    RETURN NEW;
  END IF;

  -- Respect the recipient's preferences. The master switch wins; otherwise the
  -- per-category switch for the notification's category applies. Categories the
  -- preference UI does not model (or a NULL category, which product code often
  -- leaves unset) default to send — absence of a preference is not an opt-out.
  -- A missing preferences row is likewise default-on, matching the 036 defaults.
  IF NEW.user_id IS NOT NULL THEN
    SELECT CASE
             WHEN p.email_enabled IS FALSE THEN FALSE
             WHEN NEW.category = 'onboarding' THEN COALESCE(p.email_onboarding, TRUE)
             WHEN NEW.category = 'task'       THEN COALESCE(p.email_tasks, TRUE)
             WHEN NEW.category = 'payment'    THEN COALESCE(p.email_payments, TRUE)
             WHEN NEW.category = 'reminder'   THEN COALESCE(p.email_reminders, TRUE)
             WHEN NEW.category = 'marketing'  THEN COALESCE(p.email_marketing, TRUE)
             ELSE TRUE
           END
      INTO v_pref_ok
      FROM public.notification_preferences p
     WHERE p.user_id = NEW.user_id;
    IF NOT FOUND THEN
      v_pref_ok := TRUE;
    END IF;
  END IF;
  IF v_pref_ok IS NOT TRUE THEN
    RETURN NEW;
  END IF;

  -- Absolute link for the email body; a relative app path gets the app host.
  v_action := COALESCE(NEW.action_url, NEW.link);
  IF v_action IS NOT NULL AND v_action <> '' AND v_action NOT LIKE 'http%' THEN
    v_action := 'https://app.avenize.com' || v_action;
  END IF;

  PERFORM public.queue_email(
    NEW.business_id,
    'notification_alert',
    v_recipient,
    jsonb_build_object(
      'notification_id', NEW.id,
      'title', NEW.title,
      'message', COALESCE(NEW.body, NEW.message, ''),
      'category', NEW.category,
      'action_url', COALESCE(v_action, ''),
      'action_text', COALESCE(NEW.action_text, 'Open in Avenize')
    ),
    NEW.user_id
  );

  -- Record the hand-off so the guard at the top is meaningful and the row is
  -- not re-queued. Delivery status itself lives in the email_events ledger.
  UPDATE public.notifications
     SET email_sent = TRUE,
         email_sent_at = now()
   WHERE id = NEW.id;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- A delivery fan-out must never break the notification itself.
  RETURN NEW;
END;
$fn$;

DROP TRIGGER IF EXISTS notifications_email_fanout ON public.notifications;
CREATE TRIGGER notifications_email_fanout
  AFTER INSERT ON public.notifications
  FOR EACH ROW EXECUTE FUNCTION public.notify_email_channel();

-- ---------------------------------------------------------------------------
-- 3. Assert the defect is gone. `pg_get_functiondef` is the authority on what
--    the database will execute, so inspect the stored body rather than trusting
--    the statement above to have replaced the right definition.
-- ---------------------------------------------------------------------------
DO $verify$
DECLARE
  v_def TEXT;
BEGIN
  SELECT pg_get_functiondef('public.notify_email_channel()'::regprocedure) INTO v_def;

  IF position('avnenzpwqcnqvxwvtsqb' IN v_def) > 0
     OR position('send-email-notification' IN v_def) > 0 THEN
    RAISE EXCEPTION
      'notify_email_channel() still targets the decommissioned project/edge function';
  END IF;

  IF position('queue_email' IN v_def) = 0 THEN
    RAISE EXCEPTION
      'notify_email_channel() does not route through the canonical queue_email service';
  END IF;

  IF position('EXCEPTION WHEN OTHERS' IN upper(v_def)) = 0 THEN
    RAISE EXCEPTION
      'notify_email_channel() has no exception handler; a fan-out failure would break notification inserts';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.transactional_email_templates
     WHERE key = 'notification_alert' AND active
  ) THEN
    RAISE EXCEPTION
      'notification_alert template is missing or inactive; queue_email would no-op';
  END IF;
END
$verify$;
