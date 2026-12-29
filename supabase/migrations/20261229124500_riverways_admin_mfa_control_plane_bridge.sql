-- Reuse the canonical River Ways platform-admin allowlist.
-- public.riverways_admins is the protected source of truth used by is_riverways_admin().
BEGIN;
DO $legacy_shape_guard$
BEGIN
  IF to_regclass('platform.riverways_admins') IS NOT NULL AND (
    NOT EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema='platform' AND table_name='riverways_admins' AND column_name='user_id'
    )
    OR NOT EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema='platform' AND table_name='riverways_admins' AND column_name='active'
    )
  ) THEN
    RAISE EXCEPTION 'legacy platform.riverways_admins exists but lacks the user_id/active compatibility columns; reconcile schema before enabling the MFA bridge';
  END IF;
END;
$legacy_shape_guard$;
ALTER TABLE public.riverways_admins
  ADD COLUMN IF NOT EXISTS mfa_required boolean NOT NULL DEFAULT true;
ALTER TABLE public.riverways_admins
  ALTER COLUMN mfa_required SET DEFAULT true,
  ALTER COLUMN mfa_required SET NOT NULL;
ALTER TABLE public.riverways_admins ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS riverways_admins_no_client ON public.riverways_admins;
CREATE POLICY riverways_admins_no_client ON public.riverways_admins
  FOR ALL TO anon, authenticated USING (false) WITH CHECK (false);
REVOKE ALL ON TABLE public.riverways_admins FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.riverways_admin_access_status()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $function$
DECLARE
  v_email text;
  v_mfa_required boolean := false;
  v_is_admin_member boolean := false;
BEGIN
  IF auth.uid() IS NULL THEN
    RETURN jsonb_build_object('is_admin_member',false,'mfa_required',false,'aal',auth.jwt()->>'aal');
  END IF;
  SELECT email INTO v_email FROM auth.users WHERE id = auth.uid();
  IF v_email IS NOT NULL THEN
    SELECT mfa_required INTO v_mfa_required
    FROM public.riverways_admins WHERE lower(email)=lower(v_email);
    v_is_admin_member := FOUND;
  END IF;
  -- Transitional compatibility: the existing legacy roster remains protected
  -- and read-only. Every active legacy admin is treated as MFA-required, even
  -- if its old mfa_required flag was false.
  IF NOT v_is_admin_member AND to_regclass('platform.riverways_admins') IS NOT NULL THEN
    EXECUTE 'SELECT EXISTS (SELECT 1 FROM platform.riverways_admins WHERE user_id=$1 AND active IS TRUE)'
      INTO v_is_admin_member USING auth.uid();
    IF v_is_admin_member THEN v_mfa_required := true; END IF;
  END IF;
  RETURN jsonb_build_object('is_admin_member',v_is_admin_member,
    'mfa_required',COALESCE(v_mfa_required,false),'aal',auth.jwt()->>'aal');
END;
$function$;
REVOKE ALL ON FUNCTION public.riverways_admin_access_status() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_admin_access_status() TO authenticated;

CREATE OR REPLACE FUNCTION public.is_riverways_admin()
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $function$
DECLARE
  v_email text;
  v_aal text;
  v_legacy_member boolean := false;
BEGIN
  SELECT email INTO v_email FROM auth.users WHERE id = auth.uid();
  v_aal := auth.jwt() ->> 'aal';
  IF v_email IS NULL OR v_aal IS DISTINCT FROM 'aal2' THEN RETURN false; END IF;
  IF EXISTS (
    SELECT 1 FROM public.riverways_admins
    WHERE lower(email)=lower(v_email) AND mfa_required IS TRUE
  ) THEN
    RETURN true;
  END IF;
  -- Keep the legacy roster as a temporary read-only source until its active
  -- administrator has enrolled native Supabase MFA and reconciliation is approved.
  IF to_regclass('platform.riverways_admins') IS NOT NULL THEN
    EXECUTE 'SELECT EXISTS (SELECT 1 FROM platform.riverways_admins WHERE user_id=$1 AND active IS TRUE)'
      INTO v_legacy_member USING auth.uid();
  END IF;
  RETURN COALESCE(v_legacy_member,false);
END;
$function$;
REVOKE ALL ON FUNCTION public.is_riverways_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_riverways_admin() TO authenticated;

-- Compatibility overload for production databases that still have callers
-- using is_riverways_admin(auth.uid()). It must never authorize a different
-- user ID supplied by the caller, and it delegates to the MFA-aware gate.
-- PostgreSQL cannot remove an existing input-parameter DEFAULT with
-- CREATE OR REPLACE. Drop only the legacy UUID overload, then recreate the
-- compatibility signature without a default so it cannot shadow the canonical
-- zero-argument function. The zero-argument MFA-aware authority remains intact.
DROP FUNCTION IF EXISTS public.is_riverways_admin(uuid);

CREATE FUNCTION public.is_riverways_admin(p_user_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $function$
BEGIN
  IF p_user_id IS NULL OR p_user_id IS DISTINCT FROM auth.uid() THEN
    RETURN false;
  END IF;
  RETURN public.is_riverways_admin();
END;
$function$;
REVOKE ALL ON FUNCTION public.is_riverways_admin(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_riverways_admin(uuid) TO authenticated;

-- Replace the legacy overload explicitly: CREATE OR REPLACE cannot remove or
-- reshape existing input-parameter defaults on PostgreSQL.
DROP FUNCTION IF EXISTS public.control_plane_set_riverways_admin(uuid, boolean);
CREATE FUNCTION public.control_plane_set_riverways_admin(p_user_id uuid, p_active boolean DEFAULT true)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $function$
DECLARE v_email text; v_role text;
BEGIN
  v_role := COALESCE(NULLIF(current_setting('request.jwt.claims',true),''),'{}')::jsonb ->> 'role';
  IF v_role IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'unauthorized' USING ERRCODE='42501'; END IF;
  IF p_user_id IS NULL OR p_active IS NULL THEN RAISE EXCEPTION 'user id and active state are required' USING ERRCODE='22004'; END IF;
  SELECT lower(email) INTO v_email FROM auth.users WHERE id=p_user_id;
  IF v_email IS NULL THEN RAISE EXCEPTION 'platform-admin identity must exist in auth.users' USING ERRCODE='23503'; END IF;
  IF v_email !~ '^(avenize-cert|e2e)-[0-9]+@example\.com$' THEN
    RAISE EXCEPTION 'control-plane bridge accepts disposable certification identities only' USING ERRCODE='42501';
  END IF;
  IF p_active THEN
    IF EXISTS (SELECT 1 FROM public.riverways_admins WHERE lower(email)=v_email AND added_by IS DISTINCT FROM 'control-plane') THEN
      RAISE EXCEPTION 'refusing to replace an existing River Ways administrator' USING ERRCODE='42501';
    END IF;
    UPDATE public.riverways_admins SET mfa_required=true, added_by='control-plane' WHERE lower(email)=v_email AND added_by='control-plane';
    IF NOT FOUND THEN INSERT INTO public.riverways_admins(email,added_by,mfa_required) VALUES(v_email,'control-plane',true); END IF;
  ELSE
    DELETE FROM public.riverways_admins WHERE lower(email)=v_email AND added_by='control-plane';
  END IF;
  RETURN true;
END;
$function$;
REVOKE ALL ON FUNCTION public.control_plane_set_riverways_admin(uuid,boolean) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.control_plane_set_riverways_admin(uuid,boolean) TO service_role;

DO $verify$
BEGIN
  IF EXISTS (SELECT 1 FROM public.riverways_admins WHERE mfa_required IS NOT TRUE) THEN RAISE EXCEPTION 'every River Ways platform administrator must require MFA'; END IF;
  IF has_table_privilege('anon','public.riverways_admins','SELECT')
     OR has_table_privilege('authenticated','public.riverways_admins','SELECT')
     OR has_table_privilege('service_role','public.riverways_admins','SELECT')
     OR has_table_privilege('service_role','public.riverways_admins','INSERT')
     OR has_table_privilege('service_role','public.riverways_admins','UPDATE')
     OR has_table_privilege('service_role','public.riverways_admins','DELETE') THEN
    RAISE EXCEPTION 'River Ways platform-admin roster is directly accessible to API roles';
  END IF;
  IF to_regclass('platform.riverways_admins') IS NOT NULL THEN
    IF NOT (SELECT c.relrowsecurity FROM pg_class c WHERE c.oid=to_regclass('platform.riverways_admins'))
       OR has_table_privilege('anon','platform.riverways_admins','SELECT')
       OR has_table_privilege('authenticated','platform.riverways_admins','SELECT')
       OR has_table_privilege('service_role','platform.riverways_admins','SELECT') THEN
      RAISE EXCEPTION 'legacy River Ways admin roster must remain RLS-protected and inaccessible directly to API roles';
    END IF;
  END IF;
  IF has_function_privilege('anon','public.control_plane_set_riverways_admin(uuid,boolean)','EXECUTE')
     OR has_function_privilege('authenticated','public.control_plane_set_riverways_admin(uuid,boolean)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.control_plane_set_riverways_admin(uuid,boolean)','EXECUTE')
     OR has_function_privilege('anon','public.is_riverways_admin()','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.is_riverways_admin()','EXECUTE')
     OR has_function_privilege('anon','public.is_riverways_admin(uuid)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.is_riverways_admin(uuid)','EXECUTE')
     OR EXISTS (
       SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
       WHERE n.nspname='public' AND p.proname='is_riverways_admin'
         AND p.pronargs=1 AND p.proargdefaults IS NOT NULL
     )
     OR has_function_privilege('anon','public.riverways_admin_access_status()','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.riverways_admin_access_status()','EXECUTE') THEN
    RAISE EXCEPTION 'River Ways platform-admin function grants violate the service-role/MFA contract';
  END IF;
END;
$verify$;
COMMIT;
