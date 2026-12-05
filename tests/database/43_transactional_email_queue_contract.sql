-- Transactional onboarding email queue contract.
-- Run after the email ledger reconciliation migration.
BEGIN;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'email_events'
      AND column_name = 'user_id'
  ) THEN
    RAISE EXCEPTION 'email_events.user_id is required by queue_email';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = 'public'
      AND tablename = 'email_events'
      AND indexname = 'email_events_user_rate_limit_idx'
  ) THEN
    RAISE EXCEPTION 'email_events user rate-limit index is missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.transactional_email_templates
    WHERE key = 'welcome' AND active
  ) THEN
    RAISE EXCEPTION 'active welcome transactional template is missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.transactional_email_templates
    WHERE key = 'invite' AND active
  ) THEN
    RAISE EXCEPTION 'active invite transactional template is missing';
  END IF;

  IF has_function_privilege('anon', 'public.queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute queue_email';
  END IF;

  IF has_function_privilege('authenticated', 'public.queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must not execute queue_email directly';
  END IF;

  IF NOT has_function_privilege('service_role', 'public.queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role must execute queue_email';
  END IF;
END;
$$;

ROLLBACK;
