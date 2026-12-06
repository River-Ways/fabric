\set ON_ERROR_STOP on

-- Invitation bearer tokens are inaccessible through direct table reads.
DO $$
DECLARE v_policy_qual text;
BEGIN
  IF has_table_privilege('anon', 'public.invites', 'SELECT')
     OR has_table_privilege('authenticated', 'public.invites', 'SELECT') THEN
    RAISE EXCEPTION 'invitation bearer tokens remain directly readable';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'invites'
      AND policyname IN ('Invites viewable by token or business', 'Owners/managers manage invites')
  ) THEN
    RAISE EXCEPTION 'legacy direct invitation table policies remain active';
  END IF;

  IF has_function_privilege('anon', 'public.queue_invite_email(uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.list_pending_invites(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.get_invite_join_url(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute manager-only invitation RPCs';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.queue_invite_email(uuid,text)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.list_pending_invites(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.get_invite_join_url(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated invitation manager RPCs are not executable';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'queue_invite_email'
      AND p.prosecdef IS TRUE
      AND pg_get_function_arguments(p.oid) = 'p_business_id uuid, p_email text'
  ) THEN
    RAISE EXCEPTION 'queue_invite_email does not have the expected protected business/email contract';
  END IF;

  SELECT qual INTO v_policy_qual
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'email_events'
    AND policyname = 'email_events_member_read';

  IF v_policy_qual IS NULL OR v_policy_qual NOT ILIKE '%invite%' THEN
    RAISE EXCEPTION 'member email ledger policy does not exclude invitation events';
  END IF;
END;
$$;

SELECT 'staff invitation email security: passed' AS status;
