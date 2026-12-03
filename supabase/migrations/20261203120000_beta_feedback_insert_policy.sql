-- Batch 1a: beta feedback INSERT policy.
--
-- Scope is deliberately one policy. `beta_feedback` has RLS enabled and, in
-- production, a single SELECT policy and no INSERT policy, so `authenticated`
-- holds the table INSERT grant but every submission is denied by RLS.
--
-- Deliberately NOT included (each needs its own review):
--   * analytics_events policies — production lacks analytics_events.staff_id,
--     so any policy referencing it cannot be created.
--   * track_analytics_event — granting it to authenticated is a new capability.
--
-- Apply with --single-transaction so a failure cannot leave a partial change:
--   psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 --single-transaction -f <this file>

-- Legacy permissive INSERT policy, if a database still carries it. Leaving it
-- in place would OR with the policy below and defeat the intent.
DROP POLICY IF EXISTS "Beta feedback insertable" ON public.beta_feedback;

DROP POLICY IF EXISTS "beta_feedback_insert_own_staff_business" ON public.beta_feedback;

CREATE POLICY "beta_feedback_insert_own_staff_business"
  ON public.beta_feedback FOR INSERT TO authenticated
  WITH CHECK (
    business_id IS NOT NULL
    AND staff_id IS NOT NULL
    AND EXISTS (
      SELECT 1
        FROM public.get_current_staff() cs
       WHERE cs.business_id = beta_feedback.business_id
         AND cs.id = beta_feedback.staff_id
    )
  );

-- The SELECT policy must survive this migration untouched. Fail the whole
-- transaction rather than commit a change that altered read behaviour.
DO $verify$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policy
     WHERE polrelid = 'public.beta_feedback'::regclass
       AND polname = 'beta_feedback_insert_own_staff_business'
       AND polcmd = 'a'
  ) THEN
    RAISE EXCEPTION 'beta_feedback insert policy was not created';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policy
     WHERE polrelid = 'public.beta_feedback'::regclass
       AND polname = 'Beta feedback admin only'
       AND polcmd = 'r'
  ) THEN
    RAISE EXCEPTION 'the existing beta_feedback SELECT policy is missing';
  END IF;

  IF (SELECT count(*) FROM pg_policy
       WHERE polrelid = 'public.beta_feedback'::regclass AND polcmd = 'a') <> 1 THEN
    RAISE EXCEPTION 'expected exactly one INSERT policy on beta_feedback';
  END IF;
END;
$verify$;
