-- Customer One: keep the generic transactional email queue service-only.
--
-- 998_create_all_missing_tables.sql runs after dated migrations and blanket
-- grants EXECUTE on every public function to authenticated. The earlier
-- 20261203280000 restriction is therefore re-opened by that historical grant.
-- This final, lexically-last closure restores the intended trust boundary.
--
-- Browser callers use queue_owner_welcome_email(), which derives the caller,
-- verified email, owner membership, tenant, template and recipient server-side.
-- Generic queue_email accepts caller-supplied recipients/templates and remains
-- restricted to trusted service_role callers.

DO $queue_email_authority$
BEGIN
  IF to_regprocedure('public.queue_email(uuid,text,text,jsonb,uuid)') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.queue_email(uuid,text,text,jsonb,uuid) FROM PUBLIC, anon, authenticated';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.queue_email(uuid,text,text,jsonb,uuid) TO service_role';
  END IF;
END;
$queue_email_authority$;

DO $queue_email_assertion$
BEGIN
  IF to_regprocedure('public.queue_email(uuid,text,text,jsonb,uuid)') IS NOT NULL
     AND (
       has_function_privilege('authenticated', 'public.queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE')
       OR has_function_privilege('anon', 'public.queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE')
       OR NOT has_function_privilege('service_role', 'public.queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE')
     ) THEN
    RAISE EXCEPTION 'generic queue_email must be service_role-only after blanket-grant reconciliation';
  END IF;
END;
$queue_email_assertion$;
