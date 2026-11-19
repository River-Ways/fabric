-- Handoff notifications use the canonical notifications table.
-- Notify the recipient when work is dispatched. Notify the sender when the
-- recipient accepts, declines, or completes the handoff.
-- Notifications are best-effort. A notification failure must not roll back
-- the handoff itself. The notification recipient guard remains authoritative.

CREATE OR REPLACE FUNCTION public.notify_handoff_transition()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  v_recipient UUID;
  v_type TEXT;
  v_title TEXT;
  v_message TEXT;
  v_link TEXT := '/app/handoffs';
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.status <> 'handed_off' OR NEW.to_staff_id IS NULL THEN
      RETURN NEW;
    END IF;
    v_recipient := NEW.to_staff_id;
    v_type := 'handoff_assigned';
    v_title := 'New handoff assigned';
    v_message := LEFT(COALESCE(NULLIF(BTRIM(NEW.context), ''), 'A teammate assigned work to you.'), 280);
  ELSIF TG_OP = 'UPDATE' AND NEW.status IS DISTINCT FROM OLD.status THEN
    IF NEW.status NOT IN ('accepted', 'declined', 'completed') OR NEW.from_staff_id IS NULL THEN
      RETURN NEW;
    END IF;
    v_recipient := NEW.from_staff_id;
    v_type := CASE NEW.status
      WHEN 'accepted' THEN 'handoff_accepted'
      WHEN 'declined' THEN 'handoff_declined'
      ELSE 'handoff_completed'
    END;
    v_title := CASE NEW.status
      WHEN 'accepted' THEN 'Handoff accepted'
      WHEN 'declined' THEN 'Handoff declined'
      ELSE 'Handoff completed'
    END;
    v_message := LEFT(
      COALESCE(NULLIF(BTRIM(NEW.context), ''), 'A handoff you sent has changed status.')
      || CASE WHEN NEW.status = 'declined' AND NULLIF(BTRIM(NEW.decline_reason), '') IS NOT NULL
              THEN ' — Reason: ' || BTRIM(NEW.decline_reason) ELSE '' END,
      280
    );
  ELSE
    RETURN NEW;
  END IF;

  -- Defence in depth. Do not create a notification if the target staff row
  -- does not belong to the handoff business.
  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = v_recipient AND s.business_id = NEW.business_id
  ) THEN
    RETURN NEW;
  END IF;

  BEGIN
    INSERT INTO public.notifications (
      business_id, staff_id, type, priority, title, message, link,
      source_type, related_id, is_read, created_at
    ) VALUES (
      NEW.business_id, v_recipient, v_type, 'normal', v_title, v_message,
      v_link, 'handoff', NEW.id, FALSE, NOW()
    );
  EXCEPTION WHEN OTHERS THEN
    -- The handoff state is the source of truth. Notification delivery is
    -- best-effort and must never prevent a valid transition.
    NULL;
  END;

  RETURN NEW;
END;
$fn$;

REVOKE ALL ON FUNCTION public.notify_handoff_transition() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.notify_handoff_transition() TO authenticated;

DROP TRIGGER IF EXISTS handoff_notification_on_insert ON public.handoffs;
CREATE TRIGGER handoff_notification_on_insert
  AFTER INSERT ON public.handoffs
  FOR EACH ROW EXECUTE FUNCTION public.notify_handoff_transition();

DROP TRIGGER IF EXISTS handoff_notification_on_status_change ON public.handoffs;
CREATE TRIGGER handoff_notification_on_status_change
  AFTER UPDATE OF status ON public.handoffs
  FOR EACH ROW
  WHEN (OLD.status IS DISTINCT FROM NEW.status)
  EXECUTE FUNCTION public.notify_handoff_transition();

COMMENT ON FUNCTION public.notify_handoff_transition() IS
  'Best-effort recipient notifications for handoff dispatch and lifecycle transitions. Uses the canonical notifications table and validates same-business recipient membership.';
