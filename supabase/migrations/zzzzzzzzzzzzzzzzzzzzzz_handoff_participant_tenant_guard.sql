-- Enforce tenant integrity for handoff participants at the database boundary.
-- UI filtering and handoffs RLS authorize who may dispatch; this trigger ensures
-- every referenced staff identity actually belongs to the row's business.
CREATE OR REPLACE FUNCTION public.enforce_handoff_participant_business()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
  IF NEW.from_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.staff s
    WHERE s.id = NEW.from_staff_id
      AND s.business_id = NEW.business_id
      AND s.active IS NOT FALSE
      AND s.is_active IS NOT FALSE
  ) THEN
    RAISE EXCEPTION 'handoff sender must belong to the handoff business'
      USING ERRCODE = '23514';
  END IF;

  IF NEW.to_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.staff s
    WHERE s.id = NEW.to_staff_id
      AND s.business_id = NEW.business_id
      AND s.active IS NOT FALSE
      AND s.is_active IS NOT FALSE
  ) THEN
    RAISE EXCEPTION 'handoff recipient must belong to the handoff business'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.enforce_handoff_participant_business() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_handoff_participant_business ON public.handoffs;
CREATE TRIGGER trg_handoff_participant_business
  BEFORE INSERT OR UPDATE OF business_id, from_staff_id, to_staff_id
  ON public.handoffs
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_handoff_participant_business();

DO $verify$
DECLARE
  v_n integer;
  v_def text;
BEGIN
  SELECT count(*) INTO v_n
  FROM pg_trigger
  WHERE tgrelid = 'public.handoffs'::regclass
    AND tgname = 'trg_handoff_participant_business'
    AND NOT tgisinternal;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'handoff participant tenant guard is not installed';
  END IF;

  SELECT pg_get_functiondef(
    'public.enforce_handoff_participant_business()'::regprocedure
  ) INTO v_def;
  IF position('BUSINESS_ID = NEW.BUSINESS_ID' IN upper(v_def)) = 0 THEN
    RAISE EXCEPTION 'handoff participant guard does not enforce business ownership';
  END IF;
END
$verify$;

-- Notify the receiving colleague on dispatch/re-dispatch and the sender when
-- the recipient accepts or declines. Notifications remain in-app only; the
-- existing recipient-tenant guard validates staff_id before the row is stored.
CREATE OR REPLACE FUNCTION public.notify_handoff_participants()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_recipient uuid;
  v_title text;
  v_message text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    v_recipient := NEW.to_staff_id;
    v_title := 'New handoff assigned';
    v_message := 'A colleague assigned you a handoff. Open Handoffs to review the details.';
  ELSIF NEW.status IS DISTINCT FROM OLD.status THEN
    IF NEW.status = 'accepted' THEN
      v_recipient := NEW.from_staff_id;
      v_title := 'Handoff accepted';
      v_message := 'The recipient accepted your handoff.';
    ELSIF NEW.status = 'declined' THEN
      v_recipient := NEW.from_staff_id;
      v_title := 'Handoff declined';
      v_message := 'The recipient declined your handoff. Review it and decide the next step.';
    ELSIF NEW.status = 'handed_off' AND OLD.status = 'declined' THEN
      v_recipient := NEW.to_staff_id;
      v_title := 'Handoff reassigned';
      v_message := 'A handoff has been assigned to you again. Open Handoffs to review it.';
    ELSE
      RETURN NEW;
    END IF;
  ELSE
    RETURN NEW;
  END IF;

  IF v_recipient IS NULL THEN
    RETURN NEW;
  END IF;

  INSERT INTO public.notifications (
    business_id, staff_id, type, title, message, category, channel,
    source_type, source_id, link, is_read
  ) VALUES (
    NEW.business_id, v_recipient, 'handoff', v_title, v_message, 'social',
    'in_app', 'handoff', NEW.id, '/app/handoffs', false
  );

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.notify_handoff_participants() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_notify_handoff_participants ON public.handoffs;
CREATE TRIGGER trg_notify_handoff_participants
  AFTER INSERT OR UPDATE OF status ON public.handoffs
  FOR EACH ROW
  EXECUTE FUNCTION public.notify_handoff_participants();
