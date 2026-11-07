-- P0 authorization closure for customer-portal tokens/comments and alert history.
--
-- The live database was inspected read-only on 2026-11-07. It still had:
--   * portal_sessions SELECT policy USING (true), plus client table grants;
--   * portal_comments INSERT policy WITH CHECK (true), plus client grants;
--   * alert_history UPDATE policy USING (true).
--
-- Portal session tokens are accessed only through the existing SECURITY DEFINER
-- verification RPCs. Repository search found no direct client-side portal_comments
-- table access; until a token-verifying comment RPC is implemented and tested,
-- comments are server-only. Do not reintroduce direct client grants/policies.
--
-- Alert history is system-generated. Authenticated staff may read their own
-- business' history and acknowledge rows only when the linked rule belongs to
-- one of their businesses. Anonymous clients may not mutate it.

BEGIN;

-- Portal sessions: never expose the bearer token table to API roles.
ALTER TABLE public.portal_sessions ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Sessions view token" ON public.portal_sessions;
DROP POLICY IF EXISTS "portal_sessions_authenticated_read" ON public.portal_sessions;
REVOKE ALL ON TABLE public.portal_sessions FROM PUBLIC, anon, authenticated;

-- Portal comments: fail closed until a token-verified RPC owns client writes
-- and reads. The existing policies treated all public comments as globally
-- readable and accepted arbitrary inserts with no ticket/session binding.
ALTER TABLE public.portal_comments ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Comments create portal" ON public.portal_comments;
DROP POLICY IF EXISTS "Comments view portal" ON public.portal_comments;
REVOKE ALL ON TABLE public.portal_comments FROM PUBLIC, anon, authenticated;

-- Alert history: retain authenticated read/acknowledgement functionality, but
-- bind both the old row and the resulting row to a rule in the caller's business.
DROP POLICY IF EXISTS "Alert history update" ON public.alert_history;
CREATE POLICY "Alert history update"
  ON public.alert_history
  FOR UPDATE
  TO authenticated
  USING (
    rule_id IN (
      SELECT ar.id
      FROM public.alert_rules ar
      WHERE ar.business_id IN (
        SELECT gcs.business_id FROM public.get_current_staff() AS gcs
      )
    )
  )
  WITH CHECK (
    rule_id IN (
      SELECT ar.id
      FROM public.alert_rules ar
      WHERE ar.business_id IN (
        SELECT gcs.business_id FROM public.get_current_staff() AS gcs
      )
    )
  );

-- These rows are produced by trusted backend jobs/functions, not API clients.
REVOKE INSERT, UPDATE, DELETE ON TABLE public.alert_history FROM PUBLIC, anon, authenticated;
GRANT SELECT, UPDATE ON TABLE public.alert_history TO authenticated;

-- Self-check: abort the migration if any direct portal access remains or if the
-- alert-history UPDATE boundary is not tenant-scoped for authenticated users.
DO $verify$
DECLARE
  v_policy record;
BEGIN
  IF has_table_privilege('anon', 'public.portal_sessions', 'SELECT')
     OR has_table_privilege('authenticated', 'public.portal_sessions', 'SELECT')
     OR has_table_privilege('anon', 'public.portal_sessions', 'INSERT')
     OR has_table_privilege('authenticated', 'public.portal_sessions', 'INSERT')
     OR has_table_privilege('anon', 'public.portal_sessions', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.portal_sessions', 'UPDATE') THEN
    RAISE EXCEPTION 'P0 closure failed: portal_sessions remains directly accessible';
  END IF;

  IF has_table_privilege('anon', 'public.portal_comments', 'SELECT')
     OR has_table_privilege('authenticated', 'public.portal_comments', 'SELECT')
     OR has_table_privilege('anon', 'public.portal_comments', 'INSERT')
     OR has_table_privilege('authenticated', 'public.portal_comments', 'INSERT')
     OR has_table_privilege('anon', 'public.portal_comments', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.portal_comments', 'UPDATE') THEN
    RAISE EXCEPTION 'P0 closure failed: portal_comments remains directly accessible';
  END IF;

  IF has_table_privilege('anon', 'public.alert_history', 'UPDATE')
     OR NOT has_table_privilege('authenticated', 'public.alert_history', 'SELECT')
     OR NOT has_table_privilege('authenticated', 'public.alert_history', 'UPDATE') THEN
    RAISE EXCEPTION 'P0 closure failed: alert_history grants are incorrect';
  END IF;

  SELECT * INTO v_policy
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'alert_history'
    AND policyname = 'Alert history update';

  IF v_policy.policyname IS NULL
     OR NOT ('authenticated' = ANY(v_policy.roles))
     OR ('anon' = ANY(v_policy.roles))
     OR ('public' = ANY(v_policy.roles))
     OR COALESCE(v_policy.qual, '') NOT ILIKE '%get_current_staff%'
     OR COALESCE(v_policy.with_check, '') NOT ILIKE '%get_current_staff%' THEN
    RAISE EXCEPTION 'P0 closure failed: alert_history update policy is not tenant-scoped';
  END IF;
END;
$verify$;

COMMIT;
