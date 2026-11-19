-- Close the concurrency gap in polymorphic handoff links.
-- Hold a row lock while checking tenant ownership so a concurrent delete or
-- business reassignment cannot invalidate the check before this transaction ends.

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
      PERFORM 1 FROM public.tasks
      WHERE id = NEW.entity_id AND business_id = NEW.business_id
      FOR SHARE;
      v_exists := FOUND;
    WHEN 'job' THEN
      PERFORM 1 FROM public.jobs
      WHERE id = NEW.entity_id AND business_id = NEW.business_id
      FOR SHARE;
      v_exists := FOUND;
    WHEN 'deal' THEN
      PERFORM 1 FROM public.deals
      WHERE id = NEW.entity_id AND business_id = NEW.business_id
      FOR SHARE;
      v_exists := FOUND;
    WHEN 'contact' THEN
      PERFORM 1 FROM public.contacts
      WHERE id = NEW.entity_id AND business_id = NEW.business_id
      FOR SHARE;
      v_exists := FOUND;
    ELSE
      RAISE EXCEPTION 'Unsupported linked handoff record type: %', NEW.entity_type;
  END CASE;

  IF NOT v_exists THEN
    RAISE EXCEPTION 'The linked record does not exist in this business.';
  END IF;

  RETURN NEW;
END;
$fn$;

REVOKE ALL ON FUNCTION public.guard_handoff_linked_record() FROM PUBLIC, anon, authenticated;

DO $verify$
DECLARE
  v_is_definer BOOLEAN;
  v_definition TEXT;
  v_path TEXT[];
BEGIN
  SELECT prosecdef, proconfig, pg_get_functiondef(oid)
    INTO v_is_definer, v_path, v_definition
  FROM pg_proc
  WHERE oid = 'public.guard_handoff_linked_record()'::regprocedure;

  IF v_is_definer IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'handoff linked-record guard must be SECURITY DEFINER';
  END IF;
  IF NOT ('search_path=pg_catalog, public, pg_temp' = ANY(COALESCE(v_path, ARRAY[]::text[]))) THEN
    RAISE EXCEPTION 'handoff linked-record guard search_path is not pinned';
  END IF;
  IF position('FOR SHARE' IN upper(v_definition)) = 0 THEN
    RAISE EXCEPTION 'handoff linked-record guard does not lock linked records';
  END IF;
END
$verify$;

COMMENT ON FUNCTION public.guard_handoff_linked_record() IS
  'Allows handoff links only to same-business tasks, jobs, CRM deals, or CRM contacts; locks the target row during validation.';
