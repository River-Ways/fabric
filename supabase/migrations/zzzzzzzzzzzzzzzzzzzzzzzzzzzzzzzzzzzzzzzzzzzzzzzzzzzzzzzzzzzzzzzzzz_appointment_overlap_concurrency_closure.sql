-- Serialize appointment writes per business and reject overlapping slots.
-- The public booking RPC's prior check-then-insert was vulnerable to concurrent
-- requests both observing an empty slot. This trigger protects every writer,
-- including authenticated staff CRUD, not only the public RPC.
BEGIN;

CREATE OR REPLACE FUNCTION public.enforce_appointment_no_overlap()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
BEGIN
  IF NEW.end_time <= NEW.start_time THEN
    RAISE EXCEPTION 'appointment end must be after start'
      USING ERRCODE = '22023';
  END IF;

  IF NEW.status NOT IN ('pending', 'confirmed') THEN
    RETURN NEW;
  END IF;

  -- A single business-scoped transaction lock makes the following overlap
  -- check serializable for appointment writers, including concurrent requests.
  PERFORM pg_advisory_xact_lock(hashtextextended(NEW.business_id::text, 0));

  IF EXISTS (
    SELECT 1
    FROM public.appointments a
    WHERE a.business_id = NEW.business_id
      AND a.id IS DISTINCT FROM NEW.id
      AND a.status IN ('pending', 'confirmed')
      AND (
        NEW.staff_id IS NULL
        OR a.staff_id IS NULL
        OR a.staff_id = NEW.staff_id
      )
      AND a.start_time < NEW.end_time
      AND a.end_time > NEW.start_time
  ) THEN
    RAISE EXCEPTION 'that time slot has just been taken'
      USING ERRCODE = '23505';
  END IF;

  RETURN NEW;
END;
$function$;

COMMENT ON FUNCTION public.enforce_appointment_no_overlap()
  IS 'Serializes appointment writes per business and rejects overlapping active slots for the same staff member or an unassigned slot.';

DROP TRIGGER IF EXISTS appointments_prevent_time_overlap ON public.appointments;
CREATE TRIGGER appointments_prevent_time_overlap
  BEFORE INSERT OR UPDATE OF business_id, staff_id, start_time, end_time, status
  ON public.appointments
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_appointment_no_overlap();

REVOKE ALL ON FUNCTION public.enforce_appointment_no_overlap() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.enforce_appointment_no_overlap() TO anon, authenticated, service_role;

DO $assert$
DECLARE
  v_definition text;
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'appointments'
      AND t.tgname = 'appointments_prevent_time_overlap'
      AND NOT t.tgisinternal
  ) THEN
    RAISE EXCEPTION 'appointment overlap trigger was not installed';
  END IF;

  IF NOT has_function_privilege('anon', 'public.enforce_appointment_no_overlap()', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.enforce_appointment_no_overlap()', 'EXECUTE') THEN
    RAISE EXCEPTION 'appointment overlap trigger execution grants are incomplete';
  END IF;

  SELECT pg_get_functiondef('public.enforce_appointment_no_overlap()'::regprocedure)
    INTO v_definition;
  IF position('pg_advisory_xact_lock' IN v_definition) = 0
     OR position('that time slot has just been taken' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'appointment overlap trigger is missing its lock or conflict guard';
  END IF;
END
$assert$;

COMMIT;
