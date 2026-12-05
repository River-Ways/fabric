-- Close the inherited default-PUBLIC EXECUTE grant on the transactional email queue.
-- queue-transactional-email is the authenticated boundary: it validates the user,
-- tenant membership, role, invite token and recipient before using service_role.
-- Direct RPC execution must remain unavailable to browser/API roles.
REVOKE EXECUTE ON FUNCTION public.queue_email(uuid, text, text, jsonb, uuid)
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
