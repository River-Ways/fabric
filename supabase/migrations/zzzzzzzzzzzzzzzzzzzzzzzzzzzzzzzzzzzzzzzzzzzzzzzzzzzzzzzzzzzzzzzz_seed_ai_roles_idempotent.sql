-- Make Governance Hub's first-load AI role seeding idempotent under concurrent requests.
-- The ai_agents table has no UNIQUE(business_id, role) constraint, so the
-- original ON CONFLICT DO NOTHING did not prevent duplicate role rows.
-- Serialize this RPC per business and insert only roles that are still absent.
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

  -- Transaction-scoped lock prevents two first-load requests for the same
  -- business from both observing missing roles and inserting duplicates.
  PERFORM pg_advisory_xact_lock(
    hashtextextended(
      'avenize.seed_ai_roles:' || COALESCE(p_business_id::text, '<null>'),
      0
    )
  );

  INSERT INTO public.ai_agents
    (business_id, role, name, responsibility, can_execute, requires_human_review)
  SELECT
    p_business_id,
    seed.role,
    seed.name,
    seed.responsibility,
    seed.can_execute,
    seed.requires_human_review
  FROM (VALUES
    ('observer','Observer','Detect important changes and exceptions',FALSE,TRUE),
    ('analyst','Analyst','Investigate patterns and possible explanations',FALSE,TRUE),
    ('researcher','Researcher','Retrieve relevant external information with provenance',FALSE,TRUE),
    ('forecaster','Forecaster','Estimate future outcomes with uncertainty',FALSE,TRUE),
    ('strategist','Strategist','Generate options and trade-offs',FALSE,TRUE),
    ('operator','Operator','Execute authorized low-risk actions',TRUE,TRUE),
    ('auditor','Auditor','Check whether actions achieved intended outcomes',FALSE,TRUE),
    ('teacher','Teacher','Turn validated outcomes into organizational learning',FALSE,TRUE)
  ) AS seed(role, name, responsibility, can_execute, requires_human_review)
  WHERE NOT EXISTS (
    SELECT 1
    FROM public.ai_agents existing
    WHERE existing.business_id = p_business_id
      AND existing.role = seed.role
  )
  ON CONFLICT DO NOTHING;
END;
$seed_ai_roles$;

REVOKE ALL ON FUNCTION public.seed_ai_roles(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.seed_ai_roles(uuid) TO authenticated, service_role;

COMMENT ON FUNCTION public.seed_ai_roles(uuid) IS
  'Seeds the canonical AI roles for a business. Authenticated callers must be that business owner/admin; service_role is trusted. Inserts are serialized and idempotent per business.';
