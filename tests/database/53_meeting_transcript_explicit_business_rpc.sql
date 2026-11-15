-- The transcript RPC must require an explicit tenant and caller JWT.
DO $test$
DECLARE
  v_definition text;
BEGIN
  IF to_regprocedure('public.save_transcript(uuid,uuid,text,text,integer,jsonb,text,text[])') IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: explicit-business save_transcript signature is missing';
  END IF;
  IF to_regprocedure('public.save_transcript(uuid,text,text,integer,jsonb,text,text[])') IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAIL: legacy implicit-business save_transcript signature remains';
  END IF;

  SELECT pg_get_functiondef(
    'public.save_transcript(uuid,uuid,text,text,integer,jsonb,text,text[])'::regprocedure
  ) INTO v_definition;

  IF position('auth.uid()' IN v_definition) = 0
     OR position('p_business_id' IN v_definition) = 0
     OR position('transcript_status = ''processing''' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: transcript RPC does not enforce caller, tenant and claim state';
  END IF;
  IF position('COALESCE(s.active, true)' IN v_definition) = 0
     OR position('COALESCE(s.is_active, true)' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: transcript RPC does not preserve nullable legacy active flags';
  END IF;
  RAISE NOTICE 'PASS: transcript RPC requires an authenticated direct staff actor, explicit business and processing claim';
END
$test$;
