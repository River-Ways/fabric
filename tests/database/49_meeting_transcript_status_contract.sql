-- The transcript lifecycle must accept every status used by the meeting
-- lifecycle, transcript RPC, and transcription edge function.

DO $contract$
DECLARE
  v_definition text;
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

  FOREACH v_status IN ARRAY ARRAY[
    'none', 'queued', 'pending', 'processing',
    'available', 'completed', 'failed'
  ]
  LOOP
    IF position(quote_literal(v_status) IN v_definition) = 0 THEN
      RAISE EXCEPTION 'TEST FAIL: transcript status % is not accepted', v_status;
    END IF;
  END LOOP;
END
$contract$;
