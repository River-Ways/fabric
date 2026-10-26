-- =============================================================================
-- APP RPC CONTRACT + ANON EXECUTE CLOSURE
-- =============================================================================
-- Closes three defects on the self-audit / approval RPCs. All three are
-- invisible to per-migration assertions and only reproduce on a FULL chain
-- replay or on a real call, which is why each was found by executing rather
-- than by reading.
--
-- DEFECT 1 — authorization regression on browser-called RPCs
--   `zz_rpc_role_authorization_closure.sql` (sort position 423 of 466) revokes
--   EXECUTE on run_business_health_audit / run_system_health_audit /
--   enforce_approval FROM anon, authenticated and grants only service_role.
--   All three are called from the browser:
--     src/pages/SelfAudit.tsx:57        run_system_health_audit
--     src/pages/ControlAuditHub.tsx:81  run_system_health_audit
--     src/pages/ControlAuditHub.tsx:82  run_business_health_audit
--     src/pages/Approvals.tsx:69        enforce_approval
--   so after the full chain the features are dead for every real user
--   (PostgREST resolves an RPC through the caller's role -> 404), while the
--   revoke was intended only to stop the UNAUTHENTICATED role.
--
--   The declared intent for these three is "member of the business", which each
--   body already enforces:
--     run_business_health_audit -> PERFORM public.assert_business_access(...)
--                                  plus the get_current_staff membership guard
--     enforce_approval          -> get_current_staff membership guard
--     run_system_health_audit   -> same shape
--   Effective privilege must match that intent: authenticated yes, anon no.
--
-- DEFECT 2 — the revoke itself does not hold
--   PostgreSQL grants EXECUTE to PUBLIC by default and
--   `REVOKE ... FROM anon, authenticated` does NOT remove a privilege a role
--   holds through PUBLIC. Reproduced on a fresh postgres:15 replay: `anon` can
--   execute all three. The revoke must also name PUBLIC.
--
-- DEFECT 3 — both audit bodies reference columns that do not exist on a
--   freshly-migrated database, so the RPC raises instead of auditing:
--     run_business_health_audit reads `invoices.contact_id`
--       — `invoices` has no contact_id anywhere in the chain; the canonical
--         customer attribution is `client_name` (085/086/087 already document
--         this, and scripts/verify_production_columns.py lists it as a
--         SCHEMA_DEFECT). Production carries the column only because the live
--         database was hand-extended, which is why the defect is invisible
--         there and fatal on any database built from the migration chain.
--     run_system_health_audit reads `entity_freshness.freshness_tier`
--       — the table has no such column; `freshness_tier` lives on the
--         `entity_freshness_status` VIEW (migration 080), which exists in both
--         environments. Reading the table instead of the view is the defect.
--   Both are re-declared here against the canonical shapes, preserving the
--   membership guard exactly as-is.
--
-- WHY A NEW FILE
--   This sorts after every other migration, so its definitions, GRANTs and
--   REVOKEs are the last word. Anything added later must re-assert its own
--   grants explicitly, which is the behaviour we want.
--
-- WHY EVERY PRIVILEGE STATEMENT IS GUARDED
--   A sibling closure file aborted at its 3rd statement because it named
--   apply_verified_paddle_lifecycle(...), which no migration in the chain
--   defines. With ON_ERROR_STOP=1 that aborts the apply and the remaining
--   revokes never run. Naming a function that does not exist on a given
--   database must skip, not abort. Every statement below resolves the function
--   first via to_regprocedure().
--
-- Idempotent: CREATE OR REPLACE, REVOKE and GRANT are all idempotent.
-- =============================================================================

-- ---------------------------------------------------------------------------
-- DEFECT 3 — canonical bodies. The membership guards are preserved verbatim.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.run_business_health_audit(p_business_id uuid)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $fn$
DECLARE
  v_count INTEGER := 0;
BEGIN
  PERFORM public.assert_business_access(p_business_id);
  -- Canonical tenant guard: only members of the business may use this RPC.
  IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id) THEN
    RETURN NULL;
  END IF;

  -- Canonical customer attribution is invoices.client_name; there is no
  -- contact_id column anywhere in the chain.
  INSERT INTO self_audit_findings (business_id, audit_dimension, category, severity, title, detail, entity_type, entity_id)
  SELECT p_business_id, 'business_health', 'incomplete_record', 'warning',
    'Invoice without a client', 'Invoice has no client name',
    'invoice', i.id
  FROM invoices i
  WHERE i.business_id = p_business_id
    AND (i.client_name IS NULL OR btrim(i.client_name) = '')
  ON CONFLICT DO NOTHING;

  INSERT INTO self_audit_findings (business_id, audit_dimension, category, severity, title, detail, entity_type, entity_id)
  SELECT p_business_id, 'business_health', 'financial_anomaly', 'critical',
    'Overdue invoice', CONCAT('Invoice overdue, total ', i.total),
    'invoice', i.id
  FROM invoices i WHERE i.business_id = p_business_id AND i.status = 'overdue'
  ON CONFLICT DO NOTHING;

  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN v_count;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.run_system_health_audit(p_business_id uuid)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $fn$
DECLARE
  v_count INTEGER := 0;
BEGIN
  PERFORM public.assert_business_access(p_business_id);
  -- Canonical tenant guard: only members of the business may use this RPC.
  IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id) THEN
    RETURN NULL;
  END IF;

  -- freshness_tier lives on the entity_freshness_status VIEW, not the
  -- entity_freshness table.
  INSERT INTO self_audit_findings (business_id, audit_dimension, category, severity, title, detail, entity_type, entity_id)
  SELECT p_business_id, 'system_health', 'stale_data', 'warning',
    'Stale entity: ' || ef.entity_type, 'No events for ' || ef.entity_type || ' in 30 days',
    ef.entity_type, ef.entity_id
  FROM entity_freshness_status ef
  WHERE ef.business_id = p_business_id AND ef.freshness_tier IN ('stale','old')
  ON CONFLICT DO NOTHING;

  GET DIAGNOSTICS v_count = ROW_COUNT;

  INSERT INTO self_audit_findings (business_id, audit_dimension, category, severity, title, detail, entity_type, entity_id)
  SELECT p_business_id, 'system_health', 'missing_audit_event', 'warning',
    'Work route with no audit event', CONCAT('Route ', wr.id, ' has no matching business event'),
    'work_route', wr.id
  FROM work_routes wr
  WHERE wr.business_id = p_business_id AND NOT EXISTS (
    SELECT 1 FROM business_events e
    WHERE e.business_id = p_business_id AND e.entity_type = 'work_route' AND e.entity_id = wr.id
  )
  ON CONFLICT DO NOTHING;

  RETURN v_count;
END;
$fn$;

-- ---------------------------------------------------------------------------
-- DEFECT 1 + 2 — browser-called RPCs: restore `authenticated`, close anon and
-- PUBLIC. Runs AFTER the re-declarations above so the grant is the last word.
-- ---------------------------------------------------------------------------
DO $closure$
DECLARE
  rec RECORD;
BEGIN
  FOR rec IN
    SELECT * FROM (VALUES
      ('run_business_health_audit', 'uuid'),
      ('run_system_health_audit',   'uuid'),
      ('enforce_approval',          'uuid,uuid,text,uuid,numeric,boolean')
    ) AS t(fn, args)
  LOOP
    IF to_regprocedure(format('public.%I(%s)', rec.fn, rec.args)) IS NULL THEN
      RAISE NOTICE 'skipped %(%): not present on this database', rec.fn, rec.args;
      CONTINUE;
    END IF;
    EXECUTE format('REVOKE ALL ON FUNCTION public.%I(%s) FROM PUBLIC, anon, authenticated',
                   rec.fn, rec.args);
    EXECUTE format('GRANT EXECUTE ON FUNCTION public.%I(%s) TO authenticated, service_role',
                   rec.fn, rec.args);
  END LOOP;
END
$closure$;

-- ---------------------------------------------------------------------------
-- Assertions. Each names the defect it would have caught.
-- ---------------------------------------------------------------------------
DO $verify$
DECLARE
  rec RECORD;
  v_anon BOOLEAN;
  v_auth BOOLEAN;
  v_svc  BOOLEAN;
BEGIN
  -- DEFECT 3 preconditions: the columns the bodies reference must exist.
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns
                  WHERE table_schema='public' AND table_name='invoices'
                    AND column_name='client_name') THEN
    RAISE EXCEPTION 'invoices.client_name is missing; run_business_health_audit cannot be repaired against it';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns
                  WHERE table_schema='public' AND table_name='entity_freshness_status'
                    AND column_name='freshness_tier') THEN
    RAISE EXCEPTION 'entity_freshness_status.freshness_tier is missing; run_system_health_audit cannot be repaired against it';
  END IF;

  -- DEFECT 1 + 2: effective privilege matches declared intent.
  FOR rec IN
    SELECT * FROM (VALUES
      ('run_business_health_audit', 'uuid'),
      ('run_system_health_audit',   'uuid'),
      ('enforce_approval',          'uuid,uuid,text,uuid,numeric,boolean')
    ) AS t(fn, args)
  LOOP
    IF to_regprocedure(format('public.%I(%s)', rec.fn, rec.args)) IS NULL THEN
      CONTINUE;
    END IF;
    v_anon := has_function_privilege('anon',
                format('public.%I(%s)', rec.fn, rec.args), 'EXECUTE');
    v_auth := has_function_privilege('authenticated',
                format('public.%I(%s)', rec.fn, rec.args), 'EXECUTE');
    v_svc  := has_function_privilege('service_role',
                format('public.%I(%s)', rec.fn, rec.args), 'EXECUTE');
    IF v_anon THEN
      RAISE EXCEPTION '% is executable by anon (default PUBLIC grant not removed)', rec.fn;
    END IF;
    IF NOT v_auth THEN
      RAISE EXCEPTION '% is NOT executable by authenticated, but the browser calls it', rec.fn;
    END IF;
    IF NOT v_svc THEN
      RAISE EXCEPTION '% is not executable by service_role', rec.fn;
    END IF;
  END LOOP;
END
$verify$;
