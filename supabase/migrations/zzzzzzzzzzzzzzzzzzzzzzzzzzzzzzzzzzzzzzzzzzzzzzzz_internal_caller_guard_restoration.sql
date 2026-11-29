-- ============================================================================
-- Internal-caller guard restoration for self-guarded RPCs
-- ============================================================================
-- DEFECT
-- ------
-- Two tenant-guard injectors add
--   `PERFORM public.assert_business_access(p_business_id);`
-- as the first statement of every SECURITY DEFINER plpgsql function that takes
-- a `p_business_id` argument and lacks a guard:
--
--   * 20260916193000_security_business_rpc_authorization_hardening.sql
--   * zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql
--
-- Their skip-lists cover `assert_business_access`, `is_business_member` and
-- `auth.uid()` -- but NOT `get_current_staff()`, `request.jwt.claims` or
-- `is_scheduler_context()`. A body that already resolves the caller through any
-- of those is therefore re-guarded with a blanket check that is STRICTLY
-- STRICTER than the function's own contract:
--
--   `assert_business_access` resolves the caller through `auth.uid()`. A
--   trigger, a pg_cron job, an edge function running as the service role, or a
--   webhook carries NO JWT, so `auth.uid()` is NULL and the injected guard
--   RAISES `Authentication required` before the body can run.
--
-- MEASURED blast radius (fresh 495-migration chain, postgres:15): 111 injected
-- functions. 101 already carry their own membership guard (80 via
-- get_current_staff(), 6 scheduler-aware, the rest is_riverways_admin()/
-- is_platform_admin()). Every get_current_staff body compares the resolved
-- business_id to p_business_id, so the injected guard cannot be adding a check
-- the body lacks -- it can only reject callers the body would have handled.
-- A further 5 are reachable ONLY by the service role (no `authenticated` and no
-- `anon` EXECUTE), so for them too the injected guard can only reject the
-- trusted internal caller.
--
-- CONSEQUENCES (each reproduced on a fresh chain)
--
--   * `link_entities` -- the relationship graph became unreachable from the
--     event bus again, reintroducing the P0 that
--     zzzzzzzz_link_entities_internal_callers.sql fixed (its own guard admits a
--     no-JWT server session by design). tests/database/16_cross_module_
--     journeys.sql J8 failed with `Authentication required`.
--
--   * `apply_verified_paddle_lifecycle` -- called only by the `paddle-webhook`
--     edge function through the service-role client, so a Paddle subscription
--     lifecycle webhook could never settle. tests/database/42_paddle_atomic_
--     settlement.sql failed.
--
--   * `graph_overview` -- its own guard returns an honest
--     `{"authorized": false}`; the injected guard RAISES instead, so
--     tests/database/16_cross_module_journeys.sql J7 reported the reporting
--     surface as unreadable.
--
-- FIX
-- ---
-- Rewrite the injected line into a CALLER-CLASS-AWARE guard. A browser session
-- always presents verified claims, so the membership check still runs for every
-- client path; a genuine server session (no claims at all) defers to the
-- function's own guard, which is more precise than the blanket check:
--
--   IF (coalesce(nullif(current_setting('request.jwt.claims', true), ''),
--                 '{}')::jsonb->>'sub') IS NOT NULL THEN
--     PERFORM public.assert_business_access(p_business_id);
--   END IF;
--
-- This is NOT forgeable from a browser: PostgREST sets `request.jwt.claims`
-- from the verified JWT, and an authenticated client request always carries a
-- subject.
--
-- WHICH FUNCTIONS ARE CONVERTED -- the safety rule. `anon` is the only role
-- that can call a function without a JWT, so:
--
--   convert  iff  the body has its own authorization signal
--                 OR  `anon` holds no EXECUTE (so every caller either presents
--                     claims and is still membership-checked, or is the trusted
--                     service role).
--
--   keep     iff  `anon` CAN call it and the body has NO signal of its own.
--                 Converting those would let an unauthenticated caller bypass
--                 the only check -- a real cross-tenant read/write hole.
--
-- That keeps the guard exactly where it is load-bearing
-- (MEASURED: `diagnose_business`, `is_approval_required`) and removes it only
-- where it is redundant or actively harmful.
--
-- WHY NOT delete the injected guard outright: a bare delete would leave these
-- functions without the injected check if `authenticated` is ever re-granted.
-- The conditional form is defence in depth. It matches the precedent set by
-- zzzzzzzz_internal_writer_reachability_guards.sql (save_meeting_decisions) and
-- zzzzzzzz_link_entities_internal_callers.sql.
--
-- WHY NOT narrow the injectors' skip-lists instead: that fixes fresh chains but
-- leaves every already-migrated database (including live) broken, because the
-- injectors have already run there. This file sorts LAST, so it converges fresh
-- chains and existing databases to the same definition.
--
-- Idempotent: keyed on the exact injected line, so a second apply is a no-op
-- (the line no longer matches) and an already-rewritten guard is skipped.
-- ============================================================================

DO $$
DECLARE
  r          record;
  d          text;
  v_fixed    int := 0;
  -- Functions that MUST keep the unconditional guard: `anon` can reach them and
  -- they have no authorization signal of their own. Converting any of these
  -- would let an unauthenticated caller bypass the only tenant check. Snapshot
  -- them BEFORE rewriting so the invariant can be asserted AFTER, rather than
  -- re-deriving a list that also contains pre-existing unguarded functions.
  v_protected text[] := ARRAY[]::text[];
  -- The injectors overlay `BEGIN` with `BEGIN` + this line, so the sentinel
  -- includes the leading newline and the two-space indent.
  v_injected constant text := E'BEGIN\n  PERFORM public.assert_business_access(p_business_id);';
  v_guarded  constant text :=
      E'BEGIN\n'
   || E'  IF (coalesce(nullif(current_setting(''request.jwt.claims'', true), ''''), ''{}'')::jsonb->>''sub'') IS NOT NULL THEN\n'
   || E'    PERFORM public.assert_business_access(p_business_id);\n'
   || E'  END IF;';
BEGIN
  -- Snapshot the protected set first.
  SELECT coalesce(array_agg(p.proname ORDER BY p.proname), ARRAY[]::text[]) INTO v_protected
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.prosecdef
    AND p.prolang = (SELECT oid FROM pg_language WHERE lanname = 'plpgsql')
    AND p.prosrc ~ 'BEGIN[[:space:]]+PERFORM public\.assert_business_access\(p_business_id\);'
    AND has_function_privilege('anon', p.oid, 'EXECUTE')
    AND NOT (
      p.prosrc ILIKE '%request.jwt.claims%'
      OR p.prosrc ILIKE '%get_current_staff()%'
      OR p.prosrc ILIKE '%is_scheduler_context%'
      OR p.prosrc ILIKE '%is_riverways_admin%'
      OR p.prosrc ILIKE '%is_platform_admin%'
    );

  FOR r IN
    SELECT p.oid, p.proname
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prosecdef
      AND p.prolang = (SELECT oid FROM pg_language WHERE lanname = 'plpgsql')
      -- Carries the unconditional injected guard.
      AND p.prosrc LIKE '%assert_business_access(p_business_id)%'
      -- Safety rule: has its own authorization signal, OR is unreachable by
      -- `anon` (the only role that can call without a JWT).
      AND (
        p.prosrc ILIKE '%request.jwt.claims%'
        OR p.prosrc ILIKE '%get_current_staff()%'
        OR p.prosrc ILIKE '%is_scheduler_context%'
        OR p.prosrc ILIKE '%is_riverways_admin%'
        OR p.prosrc ILIKE '%is_platform_admin%'
        OR NOT has_function_privilege('anon', p.oid, 'EXECUTE')
      )
    ORDER BY p.proname
  LOOP
    SELECT pg_get_functiondef(r.oid) INTO d;

    IF position(v_injected IN d) = 0 THEN
      -- The guard is absent or was already rewritten by an earlier closure
      -- (for example the NULL-contract file, which wraps it in
      -- `IF p_business_id IS NOT NULL THEN`). Nothing to do.
      CONTINUE;
    END IF;

    d := replace(d, v_injected, v_guarded);
    EXECUTE d;
    v_fixed := v_fixed + 1;
  END LOOP;

  RAISE NOTICE 'internal_caller_guard_restoration: rewrote % function definition(s)', v_fixed;

  -- The protected set must be untouched: none may have lost its guard.
  IF array_length(v_protected, 1) IS NOT NULL THEN
    PERFORM 1
    FROM unnest(v_protected) AS nm
    WHERE NOT EXISTS (
      SELECT 1
      FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname = 'public'
        AND p.proname = nm
        AND p.prosrc LIKE '%assert_business_access(p_business_id)%'
    );
    IF FOUND THEN
      RAISE EXCEPTION
        'an anon-callable RPC lost its tenant guard: %', array_to_string(v_protected, ', ')
        USING ERRCODE = '23514';
    END IF;
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- Assertion 1: no convertible function still carries the unconditional guard.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_bad text;
BEGIN
  SELECT string_agg(p.proname, ', ' ORDER BY p.proname) INTO v_bad
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.prosecdef
    AND p.prolang = (SELECT oid FROM pg_language WHERE lanname = 'plpgsql')
    AND p.prosrc ~ 'BEGIN[[:space:]]+PERFORM public\.assert_business_access\(p_business_id\);'
    AND (
      p.prosrc ILIKE '%request.jwt.claims%'
      OR p.prosrc ILIKE '%get_current_staff()%'
      OR p.prosrc ILIKE '%is_scheduler_context%'
      OR p.prosrc ILIKE '%is_riverways_admin%'
      OR p.prosrc ILIKE '%is_platform_admin%'
      OR NOT has_function_privilege('anon', p.oid, 'EXECUTE')
    );

  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION
      'an unconditional tenant guard still overrides a function''s own authorization (or a service-role-only function) in: %', v_bad
      USING ERRCODE = '23514';
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- Assertion 2: the internal-caller contract holds for link_entities. Exercised
-- against a real fixture so a future chain that reintroduces the browser-only
-- guard fails here rather than only in the journey suite.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_biz    uuid := gen_random_uuid();
  v_org    uuid := gen_random_uuid();
  v_src    uuid := gen_random_uuid();
  v_tgt    uuid := gen_random_uuid();
  v_before int;
  v_after  int;
BEGIN
  IF to_regprocedure('public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)') IS NULL THEN
    RAISE NOTICE 'internal_caller_guard_restoration: link_entities absent, skipping contract assertion';
    RETURN;
  END IF;

  INSERT INTO public.organizations (id, name) VALUES (v_org, 'Guard Restore Org')
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.businesses (id, name, organization_id)
    VALUES (v_biz, 'Guard Restore Biz', v_org)
    ON CONFLICT (id) DO NOTHING;

  -- Internal caller: no claims at all, exactly as a trigger, cron job or
  -- service-role edge function presents.
  PERFORM set_config('request.jwt.claims', '', false);

  SELECT count(*) INTO v_before
  FROM public.entity_relationships WHERE business_id = v_biz;

  PERFORM public.link_entities(
    v_biz, 'customer', v_src, 'relates_to', 'deal', v_tgt);

  SELECT count(*) INTO v_after
  FROM public.entity_relationships WHERE business_id = v_biz;

  IF v_after <= v_before THEN
    RAISE EXCEPTION
      'internal (no-JWT) caller could not write to the relationship graph'
      USING ERRCODE = '23514';
  END IF;

  DELETE FROM public.entity_relationships WHERE business_id = v_biz;
  DELETE FROM public.businesses WHERE id = v_biz;
  DELETE FROM public.organizations WHERE id = v_org;
  PERFORM set_config('request.jwt.claims', '', false);

  RAISE NOTICE 'internal_caller_guard_restoration: internal-caller contract verified';
END $$;

NOTIFY pgrst, 'reload schema';
