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
  ) THEN
    RAISE EXCEPTION 'handoff sender must belong to the handoff business'
      USING ERRCODE = '23514';
  END IF;

  IF NEW.to_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.staff s
    WHERE s.id = NEW.to_staff_id
      AND s.business_id = NEW.business_id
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
