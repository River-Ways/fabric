-- save_transcript must be caller-authenticated, tenant-bound to the
-- meeting's business, and conditional on the active processing claim.
DO $test$
DECLARE
  v_definition text;
BEGIN
  IF to_regprocedure('public.save_transcript(uuid,text,text,integer,jsonb,text,text[])') IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: save_transcript signature is missing';
  END IF;

  SELECT pg_get_functiondef(
    'public.save_transcript(uuid,text,text,integer,jsonb,text,text[])'::regprocedure
  ) INTO v_definition;

  IF position('auth.uid()' IN v_definition) = 0
     OR position('s.business_id = v_business_id' IN v_definition) = 0
     OR position('transcript_status = ''processing''' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: transcript RPC does not enforce caller, tenant and claim state';
  END IF;
  IF position('LIMIT 1' IN upper(v_definition)) > 0
     OR position('meeting_participants' IN v_definition) = 0
     OR position('m.staff_id = v_staff_id' IN v_definition) = 0
     OR position('mp.status IN (''invited'', ''joined'', ''left'')' IN v_definition) = 0
     OR position('COALESCE(s.active, true)' IN v_definition) = 0
     OR position('COALESCE(s.is_active, true)' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: transcript RPC lacks organizer/participant authorization, uses arbitrary membership, or drops legacy active-flag semantics';
  END IF;

  RAISE NOTICE 'PASS: transcript RPC requires caller identity, exact meeting tenant and processing claim';
END
$test$;
