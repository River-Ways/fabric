-- Reconcile the meeting transcript lifecycle contract.
--
-- Phase A created transcript_status with ('none','queued','processing',
-- 'available','failed'). Phase C later expected ('pending','processing',
-- 'completed','failed'), but ADD COLUMN IF NOT EXISTS did not replace the
-- existing column constraint. save_transcript() and transcribe-meeting write
-- 'completed', so valid transcript completion could fail at the database
-- constraint. Keep the compatible union used across the existing callers.

ALTER TABLE public.meetings
  ADD COLUMN IF NOT EXISTS transcript_status text DEFAULT 'none';

ALTER TABLE public.meetings
  DROP CONSTRAINT IF EXISTS meetings_transcript_status_check;

ALTER TABLE public.meetings
  DROP CONSTRAINT IF EXISTS meetings_transcript_status_contract_check;

ALTER TABLE public.meetings
  ADD CONSTRAINT meetings_transcript_status_contract_check
  CHECK (
    transcript_status IS NULL
    OR transcript_status IN (
      'none',
      'queued',
      'pending',
      'processing',
      'available',
      'completed',
      'failed'
    )
  );

DO $verify$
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
    RAISE EXCEPTION 'meeting transcript status contract constraint was not created';
  END IF;

  FOREACH v_status IN ARRAY ARRAY[
    'none', 'queued', 'pending', 'processing',
    'available', 'completed', 'failed'
  ]
  LOOP
    IF position(quote_literal(v_status) IN v_definition) = 0 THEN
      RAISE EXCEPTION 'meeting transcript status % is missing from the lifecycle contract', v_status;
    END IF;
  END LOOP;
END
$verify$;
