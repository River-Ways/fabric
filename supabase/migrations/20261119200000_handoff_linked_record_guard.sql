-- Validate linked handoff records at the database boundary.
-- The UI filters candidates by business; this trigger prevents forged or stale
-- entity IDs from linking a handoff to another tenant's record.

CREATE OR REPLACE FUNCTION public.guard_handoff_linked_record()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_exists BOOLEAN := FALSE;
BEGIN
  IF NEW.entity_type IS NULL AND NEW.entity_id IS NULL THEN
    RETURN NEW;
  END IF;

  IF NEW.entity_type IS NULL OR NEW.entity_id IS NULL THEN
    RAISE EXCEPTION 'A linked handoff record requires both a type and an ID.';
  END IF;

  CASE NEW.entity_type
    WHEN 'task' THEN
      SELECT EXISTS (
        SELECT 1 FROM public.tasks
        WHERE id = NEW.entity_id AND business_id = NEW.business_id
      ) INTO v_exists;
    WHEN 'job' THEN
      SELECT EXISTS (
        SELECT 1 FROM public.jobs
        WHERE id = NEW.entity_id AND business_id = NEW.business_id
      ) INTO v_exists;
    WHEN 'deal' THEN
      SELECT EXISTS (
        SELECT 1 FROM public.deals
        WHERE id = NEW.entity_id AND business_id = NEW.business_id
      ) INTO v_exists;
    WHEN 'contact' THEN
      SELECT EXISTS (
        SELECT 1 FROM public.contacts
        WHERE id = NEW.entity_id AND business_id = NEW.business_id
      ) INTO v_exists;
    ELSE
      RAISE EXCEPTION 'Unsupported linked handoff record type: %', NEW.entity_type;
  END CASE;

  IF NOT v_exists THEN
    RAISE EXCEPTION 'The linked record does not exist in this business.';
  END IF;

  RETURN NEW;
END;
$fn$;

REVOKE ALL ON FUNCTION public.guard_handoff_linked_record() FROM PUBLIC;

DROP TRIGGER IF EXISTS trg_handoff_linked_record_guard ON public.handoffs;
CREATE TRIGGER trg_handoff_linked_record_guard
  BEFORE INSERT OR UPDATE OF entity_type, entity_id, business_id
  ON public.handoffs
  FOR EACH ROW
  EXECUTE FUNCTION public.guard_handoff_linked_record();

DO $verify$
DECLARE
  v_is_definer BOOLEAN;
BEGIN
  SELECT prosecdef INTO v_is_definer
  FROM pg_proc
  WHERE oid = 'public.guard_handoff_linked_record()'::regprocedure;
  IF v_is_definer IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'handoff linked-record guard must validate through a controlled definer context';
  END IF;
END
$verify$;

COMMENT ON FUNCTION public.guard_handoff_linked_record() IS
  'Allows handoff links only to same-business tasks, jobs, CRM deals, or CRM contacts.';
