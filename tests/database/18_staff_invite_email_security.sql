\set ON_ERROR_STOP on

-- Staff invitation email delivery must never expose the bearer token to
-- ordinary business members through the member-readable delivery ledger.
DO $$
DECLARE
  v_policy_qual text;
BEGIN
  IF has_table_privilege('anon', 'public.invites', 'SELECT') THEN
    RAISE EXCEPTION 'anon can read pending invitation tokens';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'invites'
      AND policyname = 'Invites viewable by token or business'
  ) THEN
    RAISE EXCEPTION 'legacy unconditional invitation visibility policy remains active';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'invites'
      AND policyname = 'invites_manager_read'
      AND qual ILIKE '%owner%'
      AND qual ILIKE '%admin%'
      AND qual ILIKE '%manager%'
  ) THEN
    RAISE EXCEPTION 'pending invitation token reads are not restricted to invite-managing roles';
  END IF;

  IF has_function_privilege('anon', 'public.queue_invite_email(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute queue_invite_email';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.queue_invite_email(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated users cannot execute queue_invite_email';
  END IF;

  SELECT qual INTO v_policy_qual
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'email_events'
    AND policyname = 'email_events_member_read';

  IF v_policy_qual IS NULL OR v_policy_qual NOT ILIKE '%invite%' THEN
    RAISE EXCEPTION 'member email ledger policy does not exclude invitation events';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'queue_invite_email'
      AND p.prosecdef = true
      AND pg_get_function_arguments(p.oid) = 'p_token text'
  ) THEN
    RAISE EXCEPTION 'queue_invite_email must be a SECURITY DEFINER function with a token argument';
  END IF;
END;
$$;

SELECT 'staff invitation email security: passed' AS status;
