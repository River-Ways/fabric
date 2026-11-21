-- =============================================================================
-- Provision default job types for every new business.
-- =============================================================================
-- 026_job_types.sql defined on_business_created() to seed pipeline stages and
-- job types, but nothing ever attached it to the businesses table. A fresh
-- database has NO trigger calling it — the only AFTER INSERT triggers on
-- businesses are create_default_channel (005), create_default_kb_space (006),
-- ensure_business_organization and ensure_business_approval_config. So every
-- business created through create_business_and_owner (the canonical onboarding
-- path) started with an EMPTY job_types table, and ProjectsNigeria /
-- ProjectSettings silently fell back to hardcoded labels.
--
-- The pipeline-stage half of that function is deliberately NOT wired here:
-- the canonical CRM pipeline lives in crm_pipeline_stages (read by
-- subsidiaryCRM, self-healed by ensureSubsidiaryPipeline). pipeline_stages is
-- referenced by no application code, so seeding it would populate a second,
-- unused table rather than fix anything.
--
-- The trigger fires during create_business_and_owner's business INSERT, which
-- happens BEFORE the owner staff row exists. job_types' write policy requires
-- an owner/admin staff row, so the function must run as its definer to bypass
-- RLS — the same reason create_default_channel had to be hardened.
--
-- Named on_business_created_job_types so the existing test fixtures that
-- disable `on_business_created%` triggers also disable this one.
-- =============================================================================

\set ON_ERROR_STOP on

CREATE OR REPLACE FUNCTION public.seed_business_defaults()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.seed_default_job_types(NEW.id);
  RETURN NEW;
END;
$$;

COMMENT ON FUNCTION public.seed_business_defaults() IS
  'AFTER INSERT trigger on businesses: seeds the structural defaults a new workspace needs (currently job types). Idempotent — seed_default_job_types uses ON CONFLICT DO NOTHING.';

DROP TRIGGER IF EXISTS on_business_created_job_types ON public.businesses;
CREATE TRIGGER on_business_created_job_types
  AFTER INSERT ON public.businesses
  FOR EACH ROW EXECUTE FUNCTION public.seed_business_defaults();

-- Internal writer: no client caller exists (it is a trigger function), so it
-- is not executable by anon/authenticated.
REVOKE EXECUTE ON FUNCTION public.seed_business_defaults() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.seed_business_defaults() TO service_role;

-- Backfill: businesses created before this migration have no job types.
DO $$
DECLARE
  b RECORD;
BEGIN
  FOR b IN
    SELECT id FROM public.businesses
    WHERE NOT EXISTS (SELECT 1 FROM public.job_types jt WHERE jt.business_id = businesses.id)
  LOOP
    PERFORM public.seed_default_job_types(b.id);
  END LOOP;
END $$;
