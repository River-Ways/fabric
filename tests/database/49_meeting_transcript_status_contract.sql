-- The transcript lifecycle must accept every status used by the meeting
-- lifecycle, transcript RPC, and transcription edge function.

DO $contract$
DECLARE
  v_definition text;
  v_expression text;
  v_status text;
BEGIN
  SELECT pg_get_constraintdef(c.oid)
    INTO v_definition
  FROM pg_constraint c
  WHERE c.conrelid = 'public.meetings'::regclass
    AND c.conname = 'meetings_transcript_status_contract_check';

  IF v_definition IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: transcript status contract constraint is missing';
  END IF;

  SELECT pg_get_expr(c.conbin, c.conrelid)
    INTO v_expression
  FROM pg_constraint c
  WHERE c.conrelid = 'public.meetings'::regclass
    AND c.conname = 'meetings_transcript_status_contract_check';

  EXECUTE format(
    'CREATE TEMP TABLE transcript_status_contract_probe (transcript_status text, CHECK (%s))',
    v_expression
  );

  FOREACH v_status IN ARRAY ARRAY[
    'none', 'queued', 'pending', 'processing',
    'available', 'completed', 'failed'
  ]
  LOOP
    IF position(quote_literal(v_status) IN v_definition) = 0 THEN
      RAISE EXCEPTION 'TEST FAIL: transcript status % is not accepted', v_status;
    END IF;
  END LOOP;

  BEGIN
    INSERT INTO pg_temp.transcript_status_contract_probe VALUES ('not-a-valid-status');
    RAISE EXCEPTION 'TEST FAIL: invalid transcript status was accepted'
      USING ERRCODE='P0001';
  EXCEPTION
    WHEN check_violation THEN
      RAISE NOTICE 'PASS: invalid transcript status is rejected';
  END;

  DROP TABLE pg_temp.transcript_status_contract_probe;
END
$contract$;
