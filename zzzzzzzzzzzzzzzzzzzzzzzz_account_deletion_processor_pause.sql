-- Disable the legacy automatic account deletion processor.
--
-- The legacy worker deletes auth.users and then marks the request completed.
-- It does not prove deletion/pseudonymization of profile, staff, storage,
-- downstream processor or other personal data. Its eligibility query also
-- does not safely enforce ownership-transfer requirements across every
-- business membership. Keep public requests and operator review available,
-- but do not automatically erase accounts until a complete, independently
-- tested processing and evidence workflow exists.

DO $disable_processor$
DECLARE
  v_job_id bigint;
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    FOR v_job_id IN
      SELECT jobid
      FROM cron.job
      WHERE jobname = 'avenize-account-deletion-processor'
         OR command ILIKE '%/functions/v1/process-account-deletions%'
    LOOP
      PERFORM cron.unschedule(v_job_id);
    END LOOP;
  END IF;
END
$disable_processor$;

COMMENT ON FUNCTION public.claim_account_deletion_requests(integer) IS
  'Legacy automatic deletion queue. Its cron schedule is intentionally disabled until a complete personal-data purge, multi-business ownership-transfer, legal-hold, downstream deletion and completion-evidence workflow is independently certified. Do not re-enable the processor based on this queue alone.';
