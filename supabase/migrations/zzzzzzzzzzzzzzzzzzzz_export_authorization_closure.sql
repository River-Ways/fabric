-- Enforce export authority at the server boundary (P0-3).
--
-- Defect: `export-business-data` verified business *membership* but never the
-- caller's *role*. It runs with SUPABASE_SERVICE_ROLE_KEY, which bypasses RLS
-- entirely, so any `staff` member who could invoke the function received a full
-- dump of every exportable business table — including `staff`, `payroll_records`,
-- `staff_contracts` and every financial table. The role rules existed only in
-- `src/lib/permissions.ts`, i.e. client-side and trivially bypassed.
--
-- Two further server-side consequences are closed here, and the Edge Function is
-- corrected in the same change:
--
--   1. `list_exportable_business_tables()` was granted to `authenticated` and
--      returned the full table inventory to anyone — a disclosure bypass of the
--      export authorization. It now returns rows only to an export-authorized
--      caller.
--   2. `data_exports` had INSERT `WITH CHECK (user_id = auth.uid())` with no
--      business/role check, so a member could create export records for any
--      business and drive the client-side scoped-export path.
--
-- Authority model (derived from the existing client matrix in
-- src/lib/permissions.ts, not invented):
--   * Full business-wide backup  -> owner, admin.
--   * Entity-scoped export       -> follows canExport(role, module) in
--     src/lib/permissions.ts: explicit 'export' OR 'manage' grants access.
--     Entity aliases are mapped to canonical modules in the entity-aware helper.
--   * Full business-wide backup remains owner/admin only.

-- ---------- one authoritative authority resolver ----------
-- Takes an explicit user id because the Edge Function runs with the service-role
-- key, where `auth.uid()` is NULL. Active-flag gated, so an inactive or
-- offboarded member resolves to no row and therefore no authority.
CREATE OR REPLACE FUNCTION public.export_authority_for_user(p_user_id uuid)
RETURNS TABLE(
  business_id uuid,
  role text,
  can_export_business boolean,
  can_export_scoped boolean
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  SELECT s.business_id,
         s.role,
         s.role = ANY (ARRAY['owner', 'admin']),
         s.role = ANY (ARRAY['owner', 'admin', 'manager'])
  FROM public.staff s
  WHERE s.user_id = p_user_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);
$function$;

-- RLS-facing wrappers. SECURITY DEFINER so they can read the resolver regardless
-- of grants; the resolver reads `staff`, whose RLS is row-level only.
CREATE OR REPLACE FUNCTION public.can_export_business_data(p_business_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  SELECT COALESCE(bool_or(a.can_export_business), false)
    FROM public.export_authority_for_user(auth.uid()) a
   WHERE a.business_id = p_business_id;
$function$;

CREATE OR REPLACE FUNCTION public.can_export_scoped_data(p_business_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  SELECT COALESCE(bool_or(a.can_export_scoped), false)
    FROM public.export_authority_for_user(auth.uid()) a
   WHERE a.business_id = p_business_id;
$function$;

-- The resolver takes an arbitrary user id, so it must not be callable by
-- `authenticated` (that would disclose another user's business and role).
REVOKE ALL ON FUNCTION public.export_authority_for_user(uuid) FROM PUBLIC, anon, authenticated;

-- NOTE: the privilege block for the remaining export helpers is DELIBERATELY
-- at the END of this file. It used to sit here, but `data_exports_default_owner`
-- and the two-argument `can_export_scoped_data` are CREATEd further down, so
-- referencing them at this point aborted the whole file on a fresh database
-- ("function ... does not exist") and every later object — including the
-- data_exports policies — silently never landed.

-- ---------- data_exports: bind to the caller and require export authority ----------
-- business_id/user_id are nullable and the client omits them on some paths; fill
-- them from the caller so the policy can always be evaluated, then fail closed.
CREATE OR REPLACE FUNCTION public.data_exports_default_owner()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_business_id uuid;
  v_business_count integer;
BEGIN
  IF NEW.user_id IS NULL THEN
    NEW.user_id := auth.uid();
  END IF;

  -- Never infer a tenant from an arbitrary membership row. A user may belong
  -- to several businesses with different roles; require the caller to name the
  -- business, or allow inference only when exactly one active membership exists.
  IF NEW.business_id IS NULL THEN
    SELECT min(cs.business_id::text)::uuid, count(DISTINCT cs.business_id)
      INTO v_business_id, v_business_count
      FROM public.get_current_staff() cs;
    IF v_business_id IS NULL THEN
      RAISE EXCEPTION 'business_id is required for export records'
        USING ERRCODE = '23514';
    END IF;
    IF v_business_count <> 1 THEN
      RAISE EXCEPTION 'business_id is required when a user belongs to multiple businesses'
        USING ERRCODE = '23514';
    END IF;
    NEW.business_id := v_business_id;
  END IF;
  RETURN NEW;
END
$function$;

DROP TRIGGER IF EXISTS data_exports_default_owner ON public.data_exports;
CREATE TRIGGER data_exports_default_owner
  BEFORE INSERT ON public.data_exports
  FOR EACH ROW EXECUTE FUNCTION public.data_exports_default_owner();

DROP POLICY IF EXISTS "Users can create exports" ON public.data_exports;
DROP POLICY IF EXISTS data_exports_insert ON public.data_exports;
CREATE POLICY data_exports_insert ON public.data_exports
  FOR INSERT
  WITH CHECK (
    user_id = auth.uid()
    AND business_id IS NOT NULL
    AND public.can_export_scoped_data(business_id)
  );

-- Updates must not be usable to re-point an export at another business.
DROP POLICY IF EXISTS "Users can update own exports" ON public.data_exports;
DROP POLICY IF EXISTS data_exports_update ON public.data_exports;
CREATE POLICY data_exports_update ON public.data_exports
  FOR UPDATE
  USING (user_id = auth.uid() AND public.can_export_scoped_data(business_id))
  WITH CHECK (user_id = auth.uid() AND public.can_export_scoped_data(business_id));

-- ---------- table discovery must not be a disclosure bypass ----------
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

-- Entity-level scoped export authority. The one-argument helper above is retained
-- for data_exports record RLS; it is NOT sufficient authorization to read rows.
-- This function mirrors canExport(role, module) in src/lib/permissions.ts:
-- explicit 'export' permission OR module 'manage' permission grants export.
-- Unknown entity types deliberately return false.
CREATE OR REPLACE FUNCTION public.can_export_scoped_data(
  p_business_id uuid,
  p_entity_type text
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  SELECT COALESCE(bool_or(
    CASE
      -- Mirror canExport(role, module): hasPermission() returns true for an
      -- explicit 'export' permission OR a 'manage' permission. Entity aliases
      -- follow the canonical RBAC modules used by the app.
      WHEN p_entity_type = 'invoices' THEN a.role IN ('owner','admin','manager')
      WHEN p_entity_type IN ('quotes','payments') THEN a.role IN ('owner','admin','manager')
      WHEN p_entity_type = 'tasks' THEN a.role IN ('owner','admin','manager','team_lead')
      WHEN p_entity_type = 'projects' THEN a.role IN ('owner','admin','manager')
      WHEN p_entity_type = 'staff' THEN a.role IN ('owner','admin','manager')
      WHEN p_entity_type = 'contacts' THEN a.role = 'owner'
      WHEN p_entity_type = 'inventory' THEN a.role IN ('owner','admin')
      WHEN p_entity_type = 'documents' THEN a.role = 'owner'
      ELSE false
    END
  ), false)
  FROM public.export_authority_for_user(auth.uid()) a
  WHERE a.business_id = p_business_id;
$function$;

REVOKE ALL ON FUNCTION public.can_export_scoped_data(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_export_scoped_data(uuid, text) TO authenticated;

-- Rebind the record policies to the entity-aware helper as defense in depth.
-- The UI check is for a helpful error; this policy is the database boundary.
DROP POLICY IF EXISTS data_exports_insert ON public.data_exports;
CREATE POLICY data_exports_insert ON public.data_exports
  FOR INSERT
  WITH CHECK (
    user_id = auth.uid()
    AND business_id IS NOT NULL
    AND (
      (entity_type = 'all' AND public.can_export_business_data(business_id))
      OR
      (entity_type <> 'all' AND public.can_export_scoped_data(business_id, entity_type))
    )
  );

DROP POLICY IF EXISTS data_exports_update ON public.data_exports;
CREATE POLICY data_exports_update ON public.data_exports
  FOR UPDATE
  USING (
    user_id = auth.uid()
    AND (
      (entity_type = 'all' AND public.can_export_business_data(business_id))
      OR
      (entity_type <> 'all' AND public.can_export_scoped_data(business_id, entity_type))
    )
  )
  WITH CHECK (
    user_id = auth.uid()
    AND (
      (entity_type = 'all' AND public.can_export_business_data(business_id))
      OR
      (entity_type <> 'all' AND public.can_export_scoped_data(business_id, entity_type))
    )
  );

-- ---------- privileges (must run AFTER the definitions above) ----------
-- Remove direct anon grants as well as inherited PUBLIC grants. Authenticated
-- users need only the business-scoped wrappers; the raw resolver and the
-- trigger function stay private.
REVOKE ALL ON FUNCTION public.can_export_business_data(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_export_scoped_data(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_export_scoped_data(uuid, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.data_exports_default_owner() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.list_exportable_business_tables() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_export_business_data(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_export_scoped_data(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_export_scoped_data(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_exportable_business_tables() TO authenticated;
-- ---------- verify ----------
DO $verify$
DECLARE v_n integer;
BEGIN
  SELECT count(*) INTO v_n FROM pg_proc
   WHERE proname IN ('export_authority_for_user','can_export_business_data',
                     'can_export_scoped_data','data_exports_default_owner')
     AND prosecdef;
  -- Count both overloads of can_export_scoped_data: the legacy one-argument
  -- record-policy wrapper and the two-argument entity-aware authorization.
  IF v_n <> 5 THEN
    RAISE EXCEPTION 'export authority helpers missing or not SECURITY DEFINER (% found; expected 5 including both scoped overloads)', v_n;
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
     WHERE schemaname='public' AND tablename='data_exports' AND cmd='INSERT'
       AND (
         COALESCE(with_check,'') NOT LIKE '%can_export_scoped_data%'
         OR COALESCE(with_check,'') NOT LIKE '%can_export_business_data%'
       )
  ) THEN
    RAISE EXCEPTION 'a data_exports INSERT policy does not enforce both full-backup and scoped export authority';
  END IF;

  SELECT count(*) INTO v_n FROM pg_policies
   WHERE schemaname='public' AND tablename='data_exports' AND cmd='INSERT';
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'expected 1 data_exports INSERT policy, found %', v_n;
  END IF;

  SELECT count(*) INTO v_n FROM pg_trigger
   WHERE tgrelid='public.data_exports'::regclass
     AND tgname='data_exports_default_owner' AND NOT tgisinternal;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'data_exports_default_owner trigger missing';
  END IF;

  -- Check effective ACLs, not just the text of REVOKE statements. Explicit
  -- grants to anon can survive revoking PUBLIC, so test both principals.
  IF has_function_privilege('anon', 'public.can_export_business_data(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.can_export_scoped_data(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.can_export_scoped_data(uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.export_authority_for_user(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.list_exportable_business_tables()', 'EXECUTE') THEN
    RAISE EXCEPTION 'anonymous role retains execution access to an export authorization helper';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.can_export_business_data(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.can_export_scoped_data(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.can_export_scoped_data(uuid,text)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.list_exportable_business_tables()', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated role lacks execution access to a required business-scoped export wrapper';
  END IF;

  IF has_function_privilege('authenticated', 'public.export_authority_for_user(uuid)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.data_exports_default_owner()', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated role can execute an internal export helper directly';
  END IF;
END
$verify$;
