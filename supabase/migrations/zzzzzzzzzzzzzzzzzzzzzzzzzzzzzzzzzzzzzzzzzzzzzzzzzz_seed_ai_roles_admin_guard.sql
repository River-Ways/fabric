-- Restore the Governance Hub first-run AI role seeding RPC with a
-- tenant-scoped owner/admin guard. The old global deny-list treated it as
-- service-only even though GovernanceHub calls it directly for empty setups.
CREATE OR REPLACE FUNCTION public.seed_ai_roles(p_business_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $seed_ai_roles$
BEGIN
  IF COALESCE(auth.role(), '') <> 'service_role' THEN
    IF auth.uid() IS NULL
       OR NOT public.has_business_role(p_business_id, ARRAY['owner','admin']) THEN
      RAISE EXCEPTION 'Unauthorized: owner or admin role required'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  INSERT INTO public.ai_agents
    (business_id, role, name, responsibility, can_execute, requires_human_review)
  VALUES
    (p_business_id,'observer','Observer','Detect important changes and exceptions',FALSE,TRUE),
    (p_business_id,'analyst','Analyst','Investigate patterns and possible explanations',FALSE,TRUE),
    (p_business_id,'researcher','Researcher','Retrieve relevant external information with provenance',FALSE,TRUE),
    (p_business_id,'forecaster','Forecaster','Estimate future outcomes with uncertainty',FALSE,TRUE),
    (p_business_id,'strategist','Strategist','Generate options and trade-offs',FALSE,TRUE),
    (p_business_id,'operator','Operator','Execute authorized low-risk actions',TRUE,TRUE),
    (p_business_id,'auditor','Auditor','Check whether actions achieved intended outcomes',FALSE,TRUE),
    (p_business_id,'teacher','Teacher','Turn validated outcomes into organizational learning',FALSE,TRUE)
  ON CONFLICT DO NOTHING;
END;
$seed_ai_roles$;

REVOKE ALL ON FUNCTION public.seed_ai_roles(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.seed_ai_roles(uuid) TO authenticated, service_role;

COMMENT ON FUNCTION public.seed_ai_roles(uuid) IS
  'Seeds the canonical AI roles for a business. Authenticated callers must be that business owner/admin; service_role is trusted.';
