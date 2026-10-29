-- ============================================================================
-- can_access_module — restore the documented contract (CANDIDATE, NOT APPLIED)
-- ============================================================================
--
-- STATUS: rehearsed candidate. NOT applied to production. Do not apply without
--         the product decision recorded in
--         docs/operations/MODULE_ACCESS_DECISION_2026-10-29.md and Developer 2
--         owning the live apply.
--
-- WHY THIS FILE EXISTS
--   The live database and the committed migration chain disagree about this
--   function's RETURN TYPE, and neither side is correct on its own:
--
--     LIVE   (out-of-band, never committed):
--       RETURNS jsonb; returns {can_access, entitled, ready:true}; NEVER reads
--       module_status; COALESCE(features->>key, true) => an unknown module and
--       a module with no readiness row BOTH return can_access = true.
--       => violates Commercial Constitution rule 5 ("Unknown modules fail
--          closed") and drops the readiness gate entirely.
--
--     CHAIN  (20260101000005_two_flag_module_gate.sql):
--       RETURNS TABLE(can_access, entitled, ready, min_tier, current_tier);
--       correct fail-closed logic for unknown modules -- BUT no tenant guard,
--       no SECURITY DEFINER, and no ACL re-assertion.
--
--   This file MERGES the two: the committed chain's fail-closed semantics
--   (plus its catalog-driven tier logic) carried in the live version's safe
--   execution envelope (tenant guard + SECURITY DEFINER + pinned search_path),
--   with the privilege surface explicitly restored.
--
--   It must sort AFTER every other migration because 998_create_all_missing_tables
--   GRANTs EXECUTE on all functions, and the live ACL is narrower than the
--   PostgreSQL default. Anything that sorts before 998 cannot hold a REVOKE.
--
-- RETURN SHAPE IS A BREAKING CHANGE FOR ANY REMAINING jsonb CALLER.
--   The frontend (src/lib/useModuleAccess.ts) reads OBJECT fields, so it already
--   tolerates a TABLE(...) single-row result -- PostgREST renders a single-row
--   TABLE as a JSON object, not an array. The real client-side gap is
--   list_accessible_modules, which the committed chain declares with THREE
--   columns while the client requires can_access. Fixed in section 3.
--
-- ROLLBACK: re-run the live body captured in
--   docs/operations/MODULE_ACCESS_DECISION_2026-10-29.md (Appendix A).
--   It is stored verbatim so this change is reversible without guesswork.
-- ============================================================================

\set ON_ERROR_STOP on

-- ---------------------------------------------------------------------------
-- 1. can_access_module — fail closed, catalog-driven, tenant-guarded
-- ---------------------------------------------------------------------------
-- A DROP is REQUIRED, not stylistic: PostgreSQL cannot change a function's
-- return type via CREATE OR REPLACE, and dropping discards the ACL (the
-- recreated function would fall back to PUBLIC EXECUTE). Both facts are why
-- section 2 re-asserts privileges explicitly.
--
-- NOT `CASCADE`: nothing in the chain depends on this function, and a blind
-- cascade could silently drop a dependent object. If a dependency exists the
-- apply must fail loudly and be reviewed.
DROP FUNCTION IF EXISTS public.can_access_module(uuid, text);

CREATE OR REPLACE FUNCTION public.can_access_module(
  p_business_id UUID,
  p_module_key  TEXT
)
RETURNS TABLE(
  can_access   BOOLEAN,
  entitled     BOOLEAN,
  ready        BOOLEAN,
  min_tier     INTEGER,
  current_tier INTEGER
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_caller_business UUID;
  v_min_tier        INTEGER;
  v_ready           BOOLEAN;
  v_current_tier    INTEGER;
BEGIN
  -- Tenant guard, preserved from the live version. SECURITY DEFINER bypasses
  -- RLS, so this is the ONLY thing standing between a caller and another
  -- tenant's entitlement row. assert_business_access raises for non-members.
  PERFORM public.assert_business_access(p_business_id);

  SELECT cs.business_id INTO v_caller_business
    FROM public.get_current_staff() cs
   WHERE cs.business_id = p_business_id
   LIMIT 1;

  IF v_caller_business IS NULL OR v_caller_business IS DISTINCT FROM p_business_id THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  -- Unknown module -> deny. Fail closed (Commercial Constitution rule 5).
  -- min_tier NULL means the module is in no catalog, so there is nothing to
  -- entitle and nothing to verify: deny rather than fall back to the
  -- entitlement map, whose absent keys are indistinguishable from "granted".
  SELECT m.min_plan_tier INTO v_min_tier
    FROM public.module_plan_tiers m
   WHERE m.module_key = p_module_key;

  IF v_min_tier IS NULL THEN
    RETURN QUERY SELECT false, false, false, NULL::INTEGER, NULL::INTEGER;
    RETURN;
  END IF;

  -- Readiness. Absent row = NOT ready. The live version hardcoded true, which
  -- silently disabled the readiness safety net for every module.
  SELECT COALESCE(s.ready, false) INTO v_ready
    FROM public.module_status s
   WHERE s.module_key = p_module_key;

  v_ready := COALESCE(v_ready, false);
  v_current_tier := public.resolve_plan_tier(p_business_id);

  RETURN QUERY SELECT
    (v_current_tier >= v_min_tier) AND v_ready,  -- can_access: both flags
    (v_current_tier >= v_min_tier),              -- entitled
    v_ready,                                     -- ready
    v_min_tier,
    v_current_tier;
END;
$function$;

-- ---------------------------------------------------------------------------
-- 2. Re-assert the privilege surface
-- ---------------------------------------------------------------------------
-- Dropping the function reset its ACL to the PostgreSQL default, which grants
-- EXECUTE to PUBLIC -- i.e. to anon. The live ACL deliberately did not.
-- Order matters: REVOKE from PUBLIC before granting to specific roles.
REVOKE ALL ON FUNCTION public.can_access_module(uuid, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.can_access_module(uuid, text) FROM anon;
GRANT EXECUTE ON FUNCTION public.can_access_module(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_access_module(uuid, text) TO service_role;

-- ---------------------------------------------------------------------------
-- 3. list_accessible_modules — same contract, SAME RETURN SHAPE AS THE CLIENT
-- ---------------------------------------------------------------------------
-- The committed chain declares (module_key, ready, entitled) but
-- src/lib/useModuleAccess.ts filters on `r.can_access === true`. With the
-- committed signature that field is undefined, so EVERY module was filtered
-- out and the sidebar's module gate would show an empty set. The live version
-- already returns can_access; this restores that column while keeping the
-- fail-closed, catalog-driven semantics.
DROP FUNCTION IF EXISTS public.list_accessible_modules(uuid);

CREATE OR REPLACE FUNCTION public.list_accessible_modules(p_business_id UUID)
RETURNS TABLE(
  module_key TEXT,
  can_access BOOLEAN,
  entitled   BOOLEAN,
  ready      BOOLEAN
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_caller_business UUID;
  v_tier            INTEGER;
BEGIN
  PERFORM public.assert_business_access(p_business_id);

  SELECT cs.business_id INTO v_caller_business
    FROM public.get_current_staff() cs
   WHERE cs.business_id = p_business_id
   LIMIT 1;

  IF v_caller_business IS NULL OR v_caller_business IS DISTINCT FROM p_business_id THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  v_tier := public.resolve_plan_tier(p_business_id);

  -- Driven by the catalog, NOT by a hardcoded key array. The live version
  -- iterated a literal 25-key list and forced ready := true, so it reported
  -- every module as accessible for every business.
  RETURN QUERY
  SELECT t.module_key,
         (v_tier >= t.min_plan_tier) AND COALESCE(s.ready, false),
         (v_tier >= t.min_plan_tier),
         COALESCE(s.ready, false)
    FROM public.module_plan_tiers t
    LEFT JOIN public.module_status s ON s.module_key = t.module_key;
END;
$function$;

REVOKE ALL ON FUNCTION public.list_accessible_modules(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.list_accessible_modules(uuid) FROM anon;
GRANT EXECUTE ON FUNCTION public.list_accessible_modules(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_accessible_modules(uuid) TO service_role;

-- ---------------------------------------------------------------------------
-- 4. Assert the result of the repair (fail the migration, not the customer)
-- ---------------------------------------------------------------------------
DO $assert$
DECLARE
  v_ret    TEXT;
  v_anon   BOOLEAN;
  v_secdef BOOLEAN;
  v_cfg    TEXT;
BEGIN
  -- The return contract must be the canonical 5-column TABLE.
  SELECT pg_get_function_result(p.oid) INTO v_ret
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public' AND p.proname = 'can_access_module';
  IF v_ret IS NULL OR v_ret NOT LIKE 'TABLE(%' THEN
    RAISE EXCEPTION 'can_access_module did not land as TABLE(...): %', v_ret;
  END IF;

  -- anon must NOT hold EXECUTE. This is the check that would have caught the
  -- naive DROP+CREATE privilege widening.
  SELECT has_function_privilege('anon', 'public.can_access_module(uuid,text)', 'EXECUTE')
    INTO v_anon;
  IF v_anon THEN
    RAISE EXCEPTION 'REGRESSION: anon can execute can_access_module';
  END IF;

  -- The tenant guard depends on SECURITY DEFINER staying set.
  SELECT p.prosecdef INTO v_secdef
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public' AND p.proname = 'can_access_module';
  IF NOT COALESCE(v_secdef, false) THEN
    RAISE EXCEPTION 'REGRESSION: can_access_module is no longer SECURITY DEFINER';
  END IF;

  -- A mutable search_path on a SECURITY DEFINER function is a privilege-
  -- escalation vector; it must stay pinned.
  SELECT array_to_string(p.proconfig, ',') INTO v_cfg
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public' AND p.proname = 'can_access_module';
  IF v_cfg IS NULL OR v_cfg NOT LIKE '%search_path=%' THEN
    RAISE EXCEPTION 'REGRESSION: can_access_module search_path is not pinned';
  END IF;
END;
$assert$;

COMMENT ON FUNCTION public.can_access_module(uuid, text) IS
  'Authoritative module access: entitled AND ready, fail-closed for unknown '
  'modules (Commercial Constitution rule 5). Tenant-guarded; anon denied. '
  'Repairs the live jsonb divergence. See MODULE_ACCESS_DECISION_2026-10-29.md';
