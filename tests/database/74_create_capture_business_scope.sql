-- Capture creation requires active caller membership in the explicit tenant.
BEGIN;

DO $capture_business_scope$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef(
    'public.create_capture(text,text,text,uuid,uuid)'::regprocedure
  ) INTO v_definition;

  IF to_regprocedure('public.create_capture(text,text,text,uuid)') IS NOT NULL
     OR position('p_business_id uuid' IN v_definition) = 0
     OR position('s.user_id = auth.uid()' IN v_definition) = 0
     OR position('s.business_id = p_business_id' IN v_definition) = 0
     OR position('COALESCE(s.is_active, true)' IN v_definition) = 0
     OR position('COALESCE(s.active, true)' IN v_definition) = 0
     OR position('m.business_id = p_business_id' IN v_definition) = 0
     OR position('p_capture_type IS NULL' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: capture creation must bind the actor and optional meeting to the explicit business';
  END IF;

  RAISE NOTICE 'PASS: meeting capture creation is explicitly tenant-scoped';
END
$capture_business_scope$;

ROLLBACK;
