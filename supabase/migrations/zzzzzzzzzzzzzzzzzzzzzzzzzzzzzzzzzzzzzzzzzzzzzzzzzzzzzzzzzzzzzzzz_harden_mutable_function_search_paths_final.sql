-- Final security-definer search-path closure.
-- This legacy-ordered migration must remain after all timestamped and zz* files:
-- zz_rpc_role_authorization_closure.sql recreates emit_business_event later than
-- the timestamped first-pass hardening migration.
ALTER FUNCTION public.get_current_staff()
  SET search_path = public, pg_temp;

ALTER FUNCTION public.emit_business_event(
  uuid, text, text, uuid, jsonb, jsonb, text, uuid, text, numeric
)
  SET search_path = public, pg_temp;

COMMENT ON FUNCTION public.get_current_staff() IS
  'SECURITY DEFINER resolver; search_path pinned after the complete legacy migration chain.';

COMMENT ON FUNCTION public.emit_business_event(
  uuid, text, text, uuid, jsonb, jsonb, text, uuid, text, numeric
) IS
  'SECURITY DEFINER event writer; search_path pinned after the complete legacy migration chain.';
