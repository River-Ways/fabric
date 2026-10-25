-- LIVE PRODUCTION OVERRIDE (2026-10-23): the history below describes an
-- earlier fresh-chain gap. Direct pg_catalog inspection confirms that production
-- ALREADY has a functional assert_business_access(uuid) with auth.uid() and
-- active direct staff membership. It must NOT be replaced by a helper that
-- trusts a missing JWT subject or expands group-inherited membership.
-- This reviewed closure preserves the live rule and denies eight SQL-language
-- RPCs that are not client-callable in production. All changes must run via
-- per-file --single-transaction and be reapproved against the live schema.
--
-- Tenant RPC authorization closure: restore the missing guard and close the
-- cross-tenant RPC leaks it left behind.
--
-- ============================ ROOT CAUSE ============================
-- `20260916193000_security_business_rpc_authorization_hardening.sql` is the
-- migration that was supposed to bind every SECURITY DEFINER RPC accepting
-- `p_business_id` to tenant membership. It does so by *injecting* a call to
-- `public.assert_business_access(p_business_id)` into each function body.
--
-- That helper was never created. Nothing in the repository defines it:
--
--     grep -rniE "create (or replace )?function[^;]*assert_business_access" .
--     --> (no matches)
--
-- Consequences, all reproduced on a fresh postgres:15 replay of the migration
-- chain before this file:
--
--   1. The hardening migration's `EXECUTE d` for every targeted function
--      aborts with `function public.assert_business_access(uuid) does not
--      exist`, so the whole `DO` block errors out and the functions keep their
--      unguarded bodies. The pass is a silent no-op.
--
--   2. 34 live functions call the same missing helper. Every one of them is
--      broken at runtime, and several are reached from the client. Measured as
--      an authenticated member of the owning business:
--
--        owner_intelligence(uuid) -> ERROR: function ... does not exist
--        automation_health(uuid)  -> ERROR: function ... does not exist
--        discovery_overview(uuid) -> ERROR: function ... does not exist
--        compute_ebitda(uuid)     -> returns {"error":"EBITDA_COMPUTE_FAILED",
--                                            "authorized": false}
--
--      So this is both a broken-feature defect and the reason the authorization
--      layer is absent.
--
-- ======================= CROSS-TENANT LEAKS =======================
-- Because the injection pass no-opped, SECURITY DEFINER RPCs that read or write
-- tenant tables from a caller-supplied id were left reachable by any
-- `authenticated` user with no membership check at all. Confirmed against a
-- business the caller does not belong to:
--
--   cost_governor_compute_ledger(uuid, date)
--     Writes `customer_cost_ledger` for ANY business id (upsert on
--     business_id+month). A staff member of business A can overwrite business
--     B's revenue, cost and gross-margin rows, which feed the owner dashboard.
--
--   cost_governor_rollup(uuid)
--     With p_business_id NULL it loops over EVERY row of `businesses` and
--     recomputes `usage_meter_monthly` platform-wide. A single call from one
--     tenant rewrites all tenants' usage meters.
--
--   assess_four_reality_discrepancy(uuid)
--     Reads and UPDATEs `four_reality_assessments` by assessment id with no
--     tenant or ownership check.
--
--   run_report(uuid) / get_alert_actions(uuid)
--     Read `report_definitions` / `alert_action_map` by id for any business.
--
--   reconcile_email_campaign(uuid)
--     Writes `email_campaigns` status/counters by campaign id. Granted to
--     `authenticated`, though only the email Edge Functions (service role) use it.
--
--   verify_full_app_readiness()
--     Platform-wide readiness probe reachable by any authenticated user.
--
-- =========================== THE FIX ===========================
--   A. Define `assert_business_access(uuid)` so the existing guard calls work.
--      This alone restores authorization for `cost_governor`,
--      `cost_governor_limit_for` and the 34 functions that already call it, and
--      repairs their runtime failure.
--   B. Re-run the injection pass for the RPCs that still lack a guard
--      (`cost_governor_rollup`, `cost_governor_compute_ledger`,
--      `get_alert_actions`) now that the helper exists.
--   C. REVOKE EXECUTE from `authenticated` for functions that are internal-only
--      or take an entity id with no membership derivation and have no client
--      caller. `service_role` and `postgres` retain access for cron and Edge
--      Functions.
--   D. Assert every fix, so a future re-order or re-grant fails loudly here.
--
-- Ordering note: this file's prefix is one character longer than every other
-- `zz...` migration, including `zzzzzzzzzz_reconcile_998_blanket_function_grant`
-- and `20260822160000_contract_integrity_seed`. It therefore sorts last and its
-- REVOKEs cannot be undone by the `GRANT EXECUTE ON ALL FUNCTIONS` in
-- 998_create_all_missing_tables.sql.

-- ===========================================================================
-- A. The missing membership guard.
-- ===========================================================================
-- Live production security boundary (PostgreSQL 17.6, reviewed 2026-10-23):
-- assert_business_access(uuid) is already SECURITY DEFINER, owned by postgres,
-- EXECUTE granted to service_role only. It rejects sessions without auth.uid()
-- and authorizes only a currently active, direct staff membership for the
-- requested business. In particular, a missing JWT subject is NOT a trusted
-- service identity, and organization-wide inherited membership is NOT implied.
--
-- DO NOT import the role closure's is_business_member(uuid) from the full chain:
-- its "no JWT subject => allowed" shortcut is broader than production and
-- would silently relax a working authorization boundary. Pin to the exact
-- direct-membership rule instead. A future expanded membership policy requires
-- its own security review and separate approval.
CREATE OR REPLACE FUNCTION public.assert_business_access(p_business_id uuid)
RETURNS void
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor uuid := auth.uid();
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  IF p_business_id IS NULL OR NOT EXISTS (
    SELECT 1
      FROM public.staff s
     WHERE s.user_id = v_actor
       AND s.business_id = p_business_id
       AND s.is_active IS TRUE
  ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;
END $$;

-- Preserve LIVE production grants. The 60+ SECURITY DEFINER callers run as
-- their definer; ordinary browser roles do not need direct EXECUTE here.
REVOKE ALL ON FUNCTION public.assert_business_access(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.assert_business_access(uuid) TO service_role;

-- ===========================================================================
-- B. Re-run the guard injection for RPCs that still lack one.
-- ===========================================================================
-- Same shape as 20260916193000, now that the helper resolves. Idempotent: the
-- `prosrc NOT ILIKE '%assert_business_access%'` filter skips anything already
-- guarded, so re-applying this migration is a no-op.
--
-- ORDERING TRAP (2026-10-23). This block selects functions by
-- `has_function_privilege('authenticated', ..., 'EXECUTE')`. The pass that
-- REVOKEs that privilege from service-only functions lives in
-- `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_privileged_function_exposure_closure.sql`,
-- which sorts AFTER this file. At this point the revokes have not run, so the
-- predicate matches a transient SUPERSET: 118 functions instead of the 60 that
-- production actually guards. The excess includes provider-webhook and cron
-- entry points that are called with the service-role key and therefore have no
-- JWT `sub`; the strict helper above refuses them, which would break settlement
-- the moment this chain is converged onto production.
--
-- The injection therefore excludes the JWT-less entry points by name. Each name
-- below has no JWT-bearing caller: it is reached only by an Edge Function using
-- the service-role key, by pg_cron, or by the event bus, and none is
-- browser-reachable at the end of the chain. Note that the over-injection count
-- is NOT the defect by itself -- the pre-hardening chain also guards 118
-- functions and passes. The defect is that the helper is now strict, so an
-- over-injected JWT-less caller raises instead of no-opping.
-- `tests/database/52_tenant_guard_injection_scope.sql` asserts the exclusion and
-- the end-state non-callability, so a name added here without evidence fails.
DO $$
DECLARE
  r record;
  d text;
  pos integer;
BEGIN
  FOR r IN
    SELECT p.oid
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prosecdef
      AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
      AND p.proargnames @> ARRAY['p_business_id']::text[]
      AND p.prosrc NOT ILIKE '%assert_business_access%'
      AND p.prosrc NOT ILIKE '%is_business_member%'
      AND p.prosrc NOT ILIKE '%auth.uid()%'
      AND p.proname NOT IN ('get_public_profile', 'get_invite_info')
      AND p.proname NOT IN (
        -- Provider webhooks (service-role key, no JWT sub).
        'apply_verified_paddle_lifecycle',
        -- pg_cron entry points (no JWT sub).
        'detect_customer_inactive',
        'has_open_recommendation',
        -- The event bus. link_entities already carries its own claims-aware
        -- guard, added by zzzzzzzzzz_link_entities_internal_callers.sql: a
        -- server-side session with no JWT is allowed through, a browser session
        -- must prove membership. The naive injection would overwrite that with
        -- an unconditional auth.uid() test and re-break the graph.
        'link_entities'
      )
      AND p.prolang = (SELECT oid FROM pg_language WHERE lanname = 'plpgsql')
  LOOP
    SELECT pg_get_functiondef(r.oid) INTO d;
    pos := strpos(lower(d), 'begin');
    IF pos > 0 THEN
      d := overlay(d placing
        'BEGIN' || E'\n  PERFORM public.assert_business_access(p_business_id);'
        from pos for 5);
      EXECUTE d;
    END IF;
  END LOOP;
END $$;

-- ===========================================================================
-- B2. Remove the guard from JWT-less entry points.
-- ===========================================================================
-- The exclusion in section B stops THIS file from adding a guard, but an earlier
-- pass (`20260916193000_security_business_rpc_authorization_hardening.sql`)
-- already added one to some of the same functions, and that file stays where it
-- is. Once the helper became strict, those guards began to raise where they
-- previously no-opped.
--
-- MEASURED on the converged chain (2026-10-23), service_role with no JWT:
--   select public.detect_customer_inactive_all(90);
--     chain -> ERROR: Authentication required (42501)
--     base  -> 0
-- `detect_customer_inactive_all` is the body of the `avenize-detect-customer-
-- inactive` cron job (0 2 * * *). Production carries no guard on it, so a
-- converged production would silently stop issuing CustomerInactive events.
--
-- The removal is surgical: the earlier passes insert exactly
-- `PERFORM public.assert_business_access(p_business_id);` immediately after
-- BEGIN. Only that one statement is dropped. A function whose guard is
-- interleaved with other logic raises instead of being rewritten, so this pass
-- cannot quietly gut a real boundary.
DO $$
DECLARE
  r record;
  d text;
  needle text := 'PERFORM public.assert_business_access(p_business_id);';
  npos integer;
  bpos integer;
BEGIN
  FOR r IN
    SELECT p.oid, p.proname
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN (
        'apply_verified_paddle_lifecycle',
        'detect_customer_inactive',
        'has_open_recommendation',
        'link_entities'
      )
      AND p.prosrc ILIKE '%assert_business_access%'
      AND p.prolang = (SELECT oid FROM pg_language WHERE lanname = 'plpgsql')
  LOOP
    SELECT pg_get_functiondef(r.oid) INTO d;

      npos := strpos(d, needle);
      bpos := strpos(lower(d), 'begin');

      IF npos = 0 OR bpos = 0 THEN
        RAISE EXCEPTION
          'tenant rpc closure failed: % references the guard without the canonical injected statement; remove it by hand after a security review',
          r.proname;
      END IF;

      -- The guard must be the first statement of the body. Anything else means a
      -- human wrote it into the logic, which is not this pass's to remove.
      IF substring(d FROM bpos + 5 FOR npos - (bpos + 5)) !~ '^\s*$' THEN
        RAISE EXCEPTION
          'tenant rpc closure failed: % carries a guard that is not the canonical injected statement; remove it by hand after a security review',
          r.proname;
      END IF;

      d := overlay(d placing '' from npos for length(needle));
      EXECUTE d;
      RAISE NOTICE 'tenant rpc closure: removed the tenant guard from JWT-less entry point %', r.proname;
  END LOOP;
END $$;


-- `get_alert_actions(uuid)` is a SQL-language SECURITY DEFINER function, so the
-- body-injection pass above cannot reach it (there is no `BEGIN` to anchor on,
-- and rewriting a SQL body would change its shape). It reads `alert_action_map`
-- by caller-supplied business id with no membership check, so any authenticated
-- user could read another business's alert routing. The table already carries
-- `alert_action_map_business_all`, which scopes rows to the caller's business,
-- so dropping the definer rights is the correct and complete fix — the caller's
-- own membership drives the policy. Same approach 20260916193000 applies to its
-- list of SQL-language functions.
DO $$
BEGIN
  IF to_regprocedure('public.get_alert_actions(uuid)') IS NOT NULL THEN
    ALTER FUNCTION public.get_alert_actions(uuid) SECURITY INVOKER;
  END IF;
END $$;

-- ===========================================================================
-- C. Revoke EXECUTE from `authenticated` for internal-only / entity-id RPCs.
-- ===========================================================================
-- Each of these is either called only by cron or an Edge Function (service role),
-- or has no caller anywhere in the repository, or takes an entity id for which no
-- membership can be derived inside the function. None is called by the client, so
-- revoking cannot turn a working feature into a 404.
DO $$
DECLARE
  sig text;
BEGIN
  FOREACH sig IN ARRAY ARRAY[
    'public.cost_governor_rollup(uuid)',
    'public.cost_governor_compute_ledger(uuid, date)',
    'public.reconcile_email_campaign(uuid)',
    'public.verify_full_app_readiness()',
    'public.run_report(uuid)',
    'public.assess_four_reality_discrepancy(uuid)'
  ] LOOP
    BEGIN
      EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC', sig);
      EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM anon', sig);
      EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM authenticated', sig);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', sig);
    EXCEPTION
      WHEN undefined_function THEN
        RAISE NOTICE 'skipped % (not present on this database)', sig;
    END;
  END LOOP;
END $$;

-- ===========================================================================
-- C2. Eight SQL-language SECURITY DEFINER functions exposed by the partial
--     replica apply are not browser-callable in ACTUAL production.
--
-- Production pg_catalog confirmed authenticated EXECUTE=false for all eight.
-- Our objective is to preserve that live least-privilege boundary. The PL/pgSQL
-- injection pass cannot rewrite SQL-language bodies, so do not pretend a
-- missing membership guard is safe; revoke client EXECUTE instead. This does
-- not broaden existing public functionality. Do not add blanket service-role
-- GRANTs: preserve existing privileged grants per function.
-- Each can be exposed to clients only in a separately reviewed migration
-- with a tested membership-enforcing implementation.
-- ===========================================================================
DO $$
DECLARE
  sig text;
BEGIN
  FOREACH sig IN ARRAY ARRAY[
    'public.company_tree(uuid,uuid)',
    'public.has_open_recommendation(uuid,text,uuid)',
    'public.intelligence_capacity(uuid)',
    'public.intelligence_process_bottlenecks(uuid)',
    'public.intelligence_risk_anomalies(uuid)',
    'public.recommendation_effectiveness(uuid)',
    'public.recursive_neighbors(uuid,text,uuid,integer)',
    'public.resolve_canonical(uuid,text)'
  ] LOOP
    IF to_regprocedure(sig) IS NOT NULL THEN
      EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon, authenticated', sig);
    END IF;
  END LOOP;
END $$;

-- ===========================================================================
-- D. Assert the repair held.
-- ===========================================================================
DO $$
BEGIN
  -- A. The guard exists and resolves.
  IF to_regprocedure('public.assert_business_access(uuid)') IS NULL THEN
    RAISE EXCEPTION 'tenant rpc closure failed: assert_business_access(uuid) is missing';
  END IF;

  -- B. Nothing SECURITY DEFINER and authenticated-callable still accepts
  --    p_business_id without a membership predicate in its body. Language
  --    agnostic: the SQL-language `get_alert_actions` was the case the
  --    plpgsql-only filter in 20260916193000 missed.
  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prosecdef
      AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
      AND p.proargnames @> ARRAY['p_business_id']::text[]
      AND p.prosrc !~* 'assert_business_access|is_business_member|auth\.uid\(\)|get_current_staff|has_business_role|export_authority_for_user'
      AND p.proname NOT IN ('get_public_profile', 'get_invite_info')
      -- Names skipped by the injection in section B. None is browser-reachable at
      -- the end of the chain: section C/C2 above revokes client EXECUTE for some,
      -- and ..._privileged_function_exposure_closure.sql (which sorts after this
      -- file) revokes the rest. The guard is therefore not what protects them.
      -- tests/database/52_tenant_guard_injection_scope.sql asserts that end-state
      -- property for every name, so this skip cannot hide a genuinely
      -- client-callable unguarded RPC.
      AND p.proname NOT IN (
        'apply_verified_paddle_lifecycle',
        'detect_customer_inactive',
        'has_open_recommendation',
        'link_entities'
      )
  ) THEN
    RAISE EXCEPTION
      'tenant rpc closure failed: an authenticated-callable SECURITY DEFINER RPC still accepts p_business_id without a membership guard';
  END IF;

  -- B2. `get_alert_actions` must no longer run with definer rights, or the
  --     revocation above would be defeated on a database where it survived.
  IF to_regprocedure('public.get_alert_actions(uuid)') IS NOT NULL
     AND (SELECT prosecdef FROM pg_proc WHERE oid = to_regprocedure('public.get_alert_actions(uuid)')) THEN
    RAISE EXCEPTION
      'tenant rpc closure failed: get_alert_actions(uuid) is still SECURITY DEFINER';
  END IF;

  -- C. The internal-only functions are no longer authenticated-callable.
  IF EXISTS (
    SELECT 1
    FROM unnest(ARRAY[
      'public.cost_governor_rollup(uuid)',
      'public.cost_governor_compute_ledger(uuid, date)',
      'public.reconcile_email_campaign(uuid)',
      'public.verify_full_app_readiness()',
      'public.run_report(uuid)',
      'public.assess_four_reality_discrepancy(uuid)'
    ]) AS s(sig)
    WHERE to_regprocedure(s.sig) IS NOT NULL
      AND has_function_privilege('authenticated', to_regprocedure(s.sig), 'EXECUTE')
  ) THEN
    RAISE EXCEPTION
      'tenant rpc closure failed: an internal-only RPC is still authenticated-callable';
  END IF;

  -- Fail closed if a later change tries to restore the dangerous
  -- no-JWT helper or direct client execution of the privileged guard.
  IF NOT (SELECT p.prosecdef FROM pg_proc p
          WHERE p.oid = to_regprocedure('public.assert_business_access(uuid)'))
     OR has_function_privilege('anon', 'public.assert_business_access(uuid)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.assert_business_access(uuid)', 'EXECUTE')
  THEN
    RAISE EXCEPTION 'tenant rpc closure failed: live membership helper privilege/definer boundary drift';
  END IF;

  IF EXISTS (
    SELECT 1 FROM unnest(ARRAY[
      'public.company_tree(uuid,uuid)',
      'public.has_open_recommendation(uuid,text,uuid)',
      'public.intelligence_capacity(uuid)',
      'public.intelligence_process_bottlenecks(uuid)',
      'public.intelligence_risk_anomalies(uuid)',
      'public.recommendation_effectiveness(uuid)',
      'public.recursive_neighbors(uuid,text,uuid,integer)',
      'public.resolve_canonical(uuid,text)'
    ]) AS s(sig)
    WHERE to_regprocedure(s.sig) IS NOT NULL
      AND (
        has_function_privilege('anon', to_regprocedure(s.sig), 'EXECUTE')
        OR has_function_privilege('authenticated', to_regprocedure(s.sig), 'EXECUTE')
      )
  ) THEN
    RAISE EXCEPTION 'tenant rpc closure failed: SQL-language tenant RPC remains browser-executable without membership guard';
  END IF;

  RAISE NOTICE 'tenant rpc authorization closure: all assertions passed';
END $$;
