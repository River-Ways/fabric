-- Narrow P0 closure: restore the export-authority role check on
-- list_exportable_business_tables().
--
-- DEFECT (verified live 2026-10-25)
-- The live function is SECURITY DEFINER, owned by postgres, with
-- ACL {postgres=X/postgres, authenticated=X/postgres}. Its body enumerates every
-- business_id-bearing table in `public` via information_schema with NO role
-- check. Any authenticated member — including a plain `staff` member — can call
-- it and receive the names of all 363 business-id-bearing tables, including
-- avenize_payroll_runs, avenize_payroll_lines, payroll_records, payroll_runs,
-- legal_contracts, financial_audit_events, payment_transactions and staff.
--
-- IMPACT: metadata disclosure (table names), not row access. Row reads still
-- depend on each table's RLS. It is nevertheless an authorization bypass of the
-- export surface: it tells a non-privileged member exactly which restricted
-- tables exist to target.
--
-- PROVENANCE: 20260929080000_full_data_export_closeout.sql:18-25 created this
-- function WITHOUT the guard and granted it to `authenticated`. The guard was
-- written later in
-- zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql, whose own header says it
-- closes "a disclosure bypass of the export authorization". That zzz*-named
-- closure was never applied to the live database.
--
-- WHY THIS IS A SEPARATE FILE AND NOT THE WHOLE CLOSURE
-- The closure file changes 18 statements across 5 objects. Only this one object
-- is the P0. The live body references none of the closure's other objects
-- (verified: it references neither export_authority_for_user,
-- can_export_business_data, can_export_scoped_data nor get_current_staff), so the
-- guard can be restored in isolation with no dependency on the rest.
-- Deliberately NOT included here: export_authority_for_user,
-- can_export_business_data, can_export_scoped_data, data_exports_default_owner,
-- and the two data_exports policies. Those are functional work, not this P0, and
-- bundling them would widen production-change authorization beyond what was
-- reviewed and approved.
--
-- GRANT MODEL — why `authenticated` KEEPS EXECUTE
-- supabase/functions/export-business-data/index.ts:140 calls this RPC with
-- `userClient`, which is constructed from the CALLER's JWT and the anon key, not
-- the service role. So the calling role is `authenticated`, and revoking it would
-- break the legitimate export flow. The correct fix is therefore a role check
-- INSIDE the body, not a revocation. (Confirmed by the live ACL: service_role
-- does NOT hold EXECUTE, so a revocation targeting service_role would be both
-- wrong and a no-op.)
--
-- IDEMPOTENT: CREATE OR REPLACE only. No DROP, no DELETE, no data change.

CREATE OR REPLACE FUNCTION public.list_exportable_business_tables()
RETURNS TABLE(table_name text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
  SELECT c.table_name
  FROM information_schema.columns c
  JOIN information_schema.tables t
    ON t.table_schema = c.table_schema AND t.table_name = c.table_name
  WHERE c.table_schema = 'public'
    AND t.table_type = 'BASE TABLE'
    AND c.column_name = 'business_id'
    AND c.table_name NOT IN (
      'audit_logs','data_exports','api_keys','payment_gateways','payment_providers',
      'sso_connections','sso_providers','social_integrations','sms_integrations',
      'integrations','webhooks','business_entitlements','business_subscriptions'
    )
    -- Only a caller authorized to export may enumerate the exportable surface.
    AND EXISTS (
      SELECT 1 FROM public.get_current_staff() cs
      WHERE cs.role = ANY (ARRAY['owner', 'admin'])
    )
  ORDER BY c.table_name;
$function$;

-- Preserve the live grant model exactly: authenticated keeps EXECUTE (the export
-- edge function calls this with the caller's JWT), anon must not have it.
REVOKE ALL ON FUNCTION public.list_exportable_business_tables() FROM PUBLIC;
DO $grant$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.list_exportable_business_tables() FROM anon';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.list_exportable_business_tables() TO authenticated';
  END IF;
END
$grant$;

-- Post-change assertions. Fail closed: if the guard is not present, the
-- migration errors rather than leaving the disclosure open.
DO $verify$
DECLARE v_def text;
BEGIN
  SELECT pg_get_functiondef(p.oid) INTO v_def
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'list_exportable_business_tables';

  IF v_def IS NULL THEN
    RAISE EXCEPTION 'list_exportable_business_tables is missing after the fix';
  END IF;
  IF v_def NOT LIKE '%get_current_staff%' THEN
    RAISE EXCEPTION 'list_exportable_business_tables still has no caller guard';
  END IF;
  IF v_def NOT LIKE '%owner%' THEN
    RAISE EXCEPTION 'list_exportable_business_tables has no role check';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'list_exportable_business_tables'
      AND p.prosecdef
  ) THEN
    RAISE EXCEPTION 'list_exportable_business_tables lost SECURITY DEFINER';
  END IF;
END
$verify$;

notify pgrst, 'reload schema';
