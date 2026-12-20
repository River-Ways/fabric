-- The legacy 998 blanket grant runs after the original queue_email
-- privilege migration and re-grants EXECUTE to authenticated. Keep this
-- service-only queue RPC closed after every broad grant/tenant-closure pass.
REVOKE ALL ON FUNCTION public.queue_email(uuid, text, text, jsonb, uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.queue_email(uuid, text, text, jsonb, uuid)
  TO service_role;

DO $$
BEGIN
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
