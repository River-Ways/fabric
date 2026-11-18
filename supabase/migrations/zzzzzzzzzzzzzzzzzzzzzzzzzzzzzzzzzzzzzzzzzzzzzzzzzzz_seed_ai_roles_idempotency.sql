-- Make Governance Hub AI role seeding retry-safe without deleting legacy rows.
--
-- ai_agents has no UNIQUE(business_id, role) constraint, so the original
-- ON CONFLICT DO NOTHING clause did not prevent duplicate canonical roles.
-- Serialize calls per business and insert only roles that are still absent.
-- Existing rows (including any historical duplicates) are deliberately kept.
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

  -- A transaction-scoped lock closes the concurrent first-run/retry race.
  -- NULL is left to the table NOT NULL constraint for the service-role
  -- negative control in the regression test.
  IF p_business_id IS NOT NULL THEN
    PERFORM pg_advisory_xact_lock(
      hashtextextended('seed_ai_roles:' || p_business_id::text, 0)
    );
  END IF;

  INSERT INTO public.ai_agents
    (business_id, role, name, responsibility, can_execute, requires_human_review)
  SELECT
    p_business_id,
    seed.role,
    seed.name,
    seed.responsibility,
    seed.can_execute,
    TRUE
  FROM (VALUES
    ('observer','Observer','Detect important changes and exceptions',FALSE),
    ('analyst','Analyst','Investigate patterns and possible explanations',FALSE),
    ('researcher','Researcher','Retrieve relevant external information with provenance',FALSE),
    ('forecaster','Forecaster','Estimate future outcomes with uncertainty',FALSE),
    ('strategist','Strategist','Generate options and trade-offs',FALSE),
    ('operator','Operator','Execute authorized low-risk actions',TRUE),
    ('auditor','Auditor','Check whether actions achieved intended outcomes',FALSE),
    ('teacher','Teacher','Turn validated outcomes into organizational learning',FALSE)
  ) AS seed(role, name, responsibility, can_execute)
  WHERE NOT EXISTS (
    SELECT 1
    FROM public.ai_agents existing
    WHERE existing.business_id = p_business_id
      AND existing.role = seed.role
  );
END;
$seed_ai_roles$;

REVOKE ALL ON FUNCTION public.seed_ai_roles(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.seed_ai_roles(uuid) TO authenticated, service_role;

COMMENT ON FUNCTION public.seed_ai_roles(uuid) IS
  'Seeds eight canonical AI roles once per business. Authenticated callers must be that business owner/admin; service_role is trusted. Per-business advisory locking makes retries/concurrent first-run calls idempotent.';
