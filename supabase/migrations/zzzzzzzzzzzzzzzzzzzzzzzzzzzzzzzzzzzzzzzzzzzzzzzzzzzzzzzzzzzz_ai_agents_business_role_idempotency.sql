-- Make the eight canonical AI roles unique per business.
--
-- The prior seed_ai_roles() used ON CONFLICT DO NOTHING, but ai_agents only
-- had its surrogate id primary key. Every repeated call generated new UUIDs
-- and therefore inserted another copy of all eight roles.
--
-- Fail closed if existing data is ambiguous. Do not silently delete or merge
-- business records as part of a security migration.

DO $ai_agents_business_role_preflight$
DECLARE
  v_duplicate_groups bigint;
  v_existing_index oid;
  v_index_matches boolean;
BEGIN
  IF to_regclass('public.ai_agents') IS NULL THEN
    RAISE EXCEPTION 'public.ai_agents is missing; apply its canonical creator first';
  END IF;

  SELECT count(*)
    INTO v_duplicate_groups
    FROM (
      SELECT business_id, role
        FROM public.ai_agents
       GROUP BY business_id, role
      HAVING count(*) > 1
    ) duplicates;

  IF v_duplicate_groups > 0 THEN
    RAISE EXCEPTION
      'Cannot enforce one AI role per business: % duplicate business/role groups require reviewed reconciliation',
      v_duplicate_groups;
  END IF;

  SELECT c.oid
    INTO v_existing_index
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public'
     AND c.relname = 'ai_agents_business_role_uidx'
     AND c.relkind = 'i';

  IF v_existing_index IS NULL THEN
    EXECUTE
      'CREATE UNIQUE INDEX ai_agents_business_role_uidx ' ||
      'ON public.ai_agents (business_id, role)';
  ELSE
    SELECT EXISTS (
      SELECT 1
        FROM pg_index i
       WHERE i.indexrelid = v_existing_index
         AND i.indrelid = 'public.ai_agents'::regclass
         AND i.indisunique
         AND i.indisvalid
         AND i.indpred IS NULL
         AND i.indexprs IS NULL
         AND i.indnkeyatts = 2
         AND (
           SELECT array_agg(a.attname::text ORDER BY key_column.ordinality)
             FROM unnest(i.indkey) WITH ORDINALITY AS key_column(attnum, ordinality)
             JOIN pg_attribute a
               ON a.attrelid = i.indrelid
              AND a.attnum = key_column.attnum
            WHERE key_column.ordinality <= i.indnkeyatts
         ) = ARRAY['business_id', 'role']::text[]
    )
    INTO v_index_matches;

    IF NOT v_index_matches THEN
      RAISE EXCEPTION
        'public.ai_agents_business_role_uidx exists with an unexpected definition';
    END IF;
  END IF;
END
$ai_agents_business_role_preflight$;

-- Reassert the tenant-admin authorization and target the exact uniqueness
-- invariant. This prevents unrelated future unique constraints from silently
-- changing which conflicts the seed operation suppresses.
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
  ON CONFLICT (business_id, role) DO NOTHING;
END;
$seed_ai_roles$;

REVOKE ALL ON FUNCTION public.seed_ai_roles(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.seed_ai_roles(uuid) TO authenticated, service_role;

COMMENT ON FUNCTION public.seed_ai_roles(uuid) IS
  'Seeds exactly one canonical AI role per business. Authenticated callers must be that business owner/admin; service_role is trusted.';
