-- Quick capture attachment creation is explicitly tenant-scoped.
BEGIN;
DO $$
DECLARE
  v_proc regprocedure;
  v_definition text;
  v_old regprocedure;
BEGIN
  v_proc := to_regprocedure('public.create_capture_attachment(text,text,text,uuid,bigint)');
  IF v_proc IS NULL THEN RAISE EXCEPTION 'Explicit-business attachment RPC is missing'; END IF;
  IF to_regprocedure('public.create_capture_attachment(text,text,text,bigint)') IS NOT NULL THEN
    RAISE EXCEPTION 'Legacy unscoped attachment RPC still exists';
  END IF;
  SELECT pg_get_functiondef(v_proc) INTO v_definition;
  IF position('s.business_id = p_business_id' IN v_definition) = 0
     OR position('s.user_id = auth.uid()' IN v_definition) = 0
     OR position('s.is_active' IN v_definition) = 0
     OR position('s.active' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Attachment RPC does not enforce active membership in the explicit business';
  END IF;
  IF position('captures/' IN v_definition) = 0
     OR position('15728640' IN v_definition) = 0
     OR position('52428800' IN v_definition) = 0
     OR position('26214400' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Attachment path or server-side file limits regressed';
  END IF;
  IF NOT has_function_privilege('authenticated', v_proc, 'EXECUTE')
     OR has_function_privilege('anon', v_proc, 'EXECUTE') THEN
    RAISE EXCEPTION 'Attachment RPC grants are not authenticated-only';
  END IF;
END;
$$;
ROLLBACK;
