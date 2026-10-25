-- ============================================================================
-- Tenant-guard NULL-contract closure
-- ============================================================================
-- DEFECT
-- ------
-- `zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` injects
-- `PERFORM public.assert_business_access(p_business_id);` as the first statement
-- of every SECURITY DEFINER plpgsql function that takes a `p_business_id`
-- argument and lacks a guard. Its skip-list covers `assert_business_access`,
-- `is_business_member` and `auth.uid()` — but NOT `get_current_staff()`.
--
-- `assert_business_access` raises NOT_AUTHORIZED when its argument is NULL
-- (fail-closed by design). Seven functions declare
-- `p_business_id uuid DEFAULT NULL` where NULL is a *documented, meaningful*
-- value — "resolve the caller's own business" or "system scope". Those
-- functions already carried a correct guard (their own `get_current_staff()`
-- check, an `is_riverways_admin()` gate, or a service-role-only grant), so the
-- injection added a redundant second guard that is strictly stricter than the
-- function's own contract and aborts the call before the body can resolve.
--
-- MEASURED blast radius (fresh 486-migration chain, postgres:15):
--   `create_invoice(p_business_id => NULL)`  ->  NOT_AUTHORIZED
--   `create_invoice(p_business_id => <id>)`  ->  ok
-- `src/pages/FinanceNigeria.tsx` omits `p_business_id` on its only call site
-- (the body resolves it from `get_current_staff()`), so the primary
-- "create an invoice" user journey fails with `INVOICE_CREATE_FAILED`.
--
-- This is PRE-EXISTING on `origin/main` (5c8b50ca). It was invisible to every
-- gate because the only two suites that exercise `create_invoice` —
-- `05_redteam_hardening` and `14_operational_business_graph_e2e` — were
-- referenced by neither `ci.yml` nor `verify-local-ci.sh`, and
-- `05_redteam_hardening` only asserts the EXECUTE privilege without calling it.
--
-- FIX
-- ---
-- Re-point each affected guard at the *resolved* business, matching what the
-- function body itself does. Security is preserved: a supplied business id
-- still requires membership, and a caller with no staff row still resolves to
-- NULL and is denied.
--
--   (a) NULL means "my own business"  -> guard the COALESCE(resolved) value
--   (b) NULL means "system scope"     -> guard only when a business IS supplied,
--                                        leaving the function's own admin gate
--   (c) NULL means "nothing to record"-> drop the injected guard; the function's
--                                        pre-existing `get_current_staff()` guard
--                                        already returns a graceful no-op
--
-- Idempotent: each rewrite is keyed on the exact injected line, so a second
-- apply is a no-op (the line no longer matches). A guard that is already
-- rewritten is skipped, not double-rewritten.
-- ============================================================================

DO $$
DECLARE
  r        record;
  d        text;

  -- The injector writes exactly `BEGIN` + E'\n  PERFORM public.assert_business_access(p_business_id);'
  -- so the sentinel INCLUDES the leading newline and two-space indent. That
  -- matters for idempotency: the group (b) replacement keeps the call on the
  -- same line as its `IF ... THEN`, so it no longer carries the sentinel and a
  -- re-apply cannot wrap it twice. Matching the bare call without the prefix
  -- would re-match inside the replacement.
  v_sentinel constant text := E'\n  PERFORM public.assert_business_access(p_business_id);';

  -- (a) NULL -> the caller's own business. The body already computes
  --     `v_bid := COALESCE(p_business_id, v_staff.business_id)`; the guard must
  --     authorise the same value it will actually operate on.
  group_a  constant text[] := ARRAY['create_invoice', 'record_invoice_payment'];

  -- (b) NULL -> system scope, gated by the function's own admin/cron check.
  --     log_platform_error belongs here for the same reason, and its omission was
  --     a live defect in this file: it declares `p_business_id uuid DEFAULT NULL`,
  --     the injector appends the raising guard to it, and the app calls it with an
  --     explicitly nullable business id (src/lib/businessOS.ts passes
  --     `businessId ?? null`) because it is fire-and-forget telemetry. Production
  --     does not carry the guard, but the injector adds it on any replay whose body
  --     lacks an `auth.uid()` / `is_business_member` mention -- the production
  --     shape. With no group matching it, the assertion below aborts convergence on
  --     it: the repair loop cannot clear a function no group names, so the guard
  --     survives and the file fails closed at the end of the apply.
  group_b  constant text[] := ARRAY['cost_governor_rollup', 'log_governance_event', 'log_platform_error'];

  -- (c) NULL -> graceful no-op; the pre-existing get_current_staff() guard
  --     handles it and returns NULL/void rather than raising.
  group_c  constant text[] := ARRAY['record_analytics_event', 'track_analytics_event'];

  -- (d) The function's own guard already admits the pg_cron scheduler through
  --     `is_scheduler_context()` and otherwise quiet-returns. The injected
  --     RAISING guard sits BEFORE that check, so it rejects the scheduler
  --     before the escape hatch is ever evaluated -- which is precisely the
  --     path these functions exist to serve. Detected from the body rather
  --     than by name, so any future scheduler-aware function is covered.
  --
  --     `is_scheduler_context()` is not forgeable from a browser: it returns
  --     FALSE whenever JWT claims are present, and PostgREST always sets the
  --     role to anon or authenticated for a client session. Removing the
  --     injected guard therefore restores the scheduler without opening a
  --     client path -- a non-member browser caller still quiet-returns.
  --
  -- (e) The body authorises a PLATFORM operator (Riverways/Builder), who is
  --     deliberately NOT required to be a member of the business they
  --     administer. The injected membership guard would refuse a legitimate
  --     operator viewing an organisation they do not belong to, so it is
  --     removed; the function's own admin gate remains the authorization
  --     decision. Reachability is unchanged: both are revoked from anon and
  --     granted to authenticated, and `is_riverways_admin()` reads the
  --     service-role-managed allowlist.
  v_sched_aware boolean;
  v_admin_gated boolean;
  v_replacement text;
  v_fixed  int := 0;
BEGIN
  FOR r IN
    SELECT p.oid, p.proname, p.prosrc
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prolang = (SELECT oid FROM pg_language WHERE lanname = 'plpgsql')
      AND p.prosrc LIKE '%assert_business_access(p_business_id)%'
      AND (
        p.proname = ANY (group_a || group_b || group_c)
        OR p.prosrc LIKE '%is_scheduler_context()%'
        OR p.prosrc LIKE '%is_riverways_admin()%'
        OR p.prosrc LIKE '%is_platform_admin()%'
      )
    ORDER BY p.proname
  LOOP
    SELECT pg_get_functiondef(r.oid) INTO d;

    IF position(v_sentinel IN d) = 0 THEN
      -- Already corrected, or the guard was never injected. Either way there is
      -- nothing to rewrite; the assertion below is the authority on the result.
      CONTINUE;
    END IF;

    v_sched_aware := r.prosrc LIKE '%is_scheduler_context()%';
    v_admin_gated := r.prosrc LIKE '%is_riverways_admin()%'
                     OR r.prosrc LIKE '%is_platform_admin()%';

    IF v_sched_aware OR v_admin_gated THEN
      -- (d)/(e) take precedence: the body's own authorization decision is
      -- complete, and it must be allowed to run.
      v_replacement := '';
      ELSIF r.proname = ANY (group_a) THEN
        -- Guard the NULL case only. These bodies already refuse a SUPPLIED id
        -- that is not their own -- `IF v_bid IS DISTINCT FROM
        -- v_staff.business_id THEN RETURN jsonb_build_object('ok',false,
        -- 'error','NOT_AUTHORIZED')` -- and the CL-49 matrix asserts exactly
        -- that graceful envelope for a foreign id and for a nonexistent id.
        -- Guarding a supplied id here RAISES before the body can answer, which
        -- converts a documented refusal into a database error and fails that
        -- matrix; it is also strictly stricter than the function's own contract,
        -- the very defect this file exists to correct.
        --
        -- NULL still fails closed: a caller with no staff row resolves the
        -- subquery to NULL and assert_business_access(NULL) denies. LIMIT 1
        -- mirrors the body's own `SELECT * INTO v_staff FROM
        -- get_current_staff()`, which takes the first row for a user holding
        -- more than one staff row; a bare scalar subquery would raise instead.
        -- The call stays on the same line as its IF, so a re-apply cannot match
        -- the sentinel inside it.
        v_replacement := E'\n  IF p_business_id IS NULL THEN '
          || 'PERFORM public.assert_business_access((SELECT cs.business_id FROM public.get_current_staff() cs LIMIT 1)); END IF;';
    ELSIF r.proname = ANY (group_b) THEN
      -- Only a supplied business id is membership-checked; NULL is the
      -- system/admin scope the function's own gate is responsible for.
      v_replacement := E'\n  IF p_business_id IS NOT NULL THEN '
        || 'PERFORM public.assert_business_access(p_business_id); END IF;';
    ELSE
      -- group_c: the injected guard is strictly stricter than the contract and
      -- turns a graceful no-op into a hard failure. Remove it entirely.
      v_replacement := '';
    END IF;

    d := replace(d, v_sentinel, v_replacement);
    EXECUTE d;
    v_fixed := v_fixed + 1;
  END LOOP;

  RAISE NOTICE 'tenant_guard_null_contract_closure: corrected % function definition(s)', v_fixed;
END $$;

-- ---------------------------------------------------------------------------
-- Assertion: the injected guard must never override a function's own
-- authorization decision. Scoped to exactly the population the rewrite above
-- touches — a guard on a REQUIRED `p_business_id` is correct and must not be
-- flagged.
--
-- Three BAD shapes are checked.
--
--   bad 1 — a NULL-defaulted parameter guarded at statement position, which
--           rejects NULL even though the body supports it:
--             `  PERFORM public.assert_business_access(p_business_id);`
--           The correct group-(b) form keeps the call on the same line as its
--           `IF ... IS NOT NULL THEN`, so `^[[:space:]]*PERFORM` does not match.
--
--   bad 2 — a NULL-defaulted parameter guarded through a scalar subquery with
--           NO row limit, which raises on a user who holds more than one staff
--           row:
--             `assert_business_access(COALESCE(p_business_id, (SELECT ...))`
--           The correct group-(a) form carries `LIMIT 1`.
--
--   bad 3 — ANY guard present alongside a body-level escape hatch that the
--           guard would pre-empt. A raising guard evaluates before the
--           membership-OR-scheduler / admin check, so the hatch becomes dead
--           code: the pg_cron intelligence jobs and the platform-operator
--           surfaces would be refused. These functions must carry no injected
--           guard at all.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_bad text;
BEGIN
  SELECT string_agg(p.proname, ', ' ORDER BY p.proname) INTO v_bad
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.prolang = (SELECT oid FROM pg_language WHERE lanname = 'plpgsql')
    AND p.prosrc LIKE '%assert_business_access(p_business_id)%'
    AND (
      -- bad 3: any guard at all alongside an escape hatch
      p.prosrc LIKE '%is_scheduler_context()%'
      OR p.prosrc LIKE '%is_riverways_admin()%'
      OR p.prosrc LIKE '%is_platform_admin()%'
      -- bad 1 / bad 2: only meaningful for a NULL-defaulted parameter
      OR (
        pg_get_function_arguments(p.oid) ~ 'p_business_id uuid DEFAULT NULL'
        AND (
          p.prosrc ~ '(?m)^[[:space:]]*PERFORM public\.assert_business_access\(p_business_id\);'
          OR (
            p.prosrc LIKE '%assert_business_access(COALESCE(p_business_id, (SELECT%'
            AND p.prosrc NOT LIKE '%get_current_staff() cs LIMIT 1%'
          )
        )
      )
    );

  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION
      'injected tenant guard still overrides the function''s own authorization in: %', v_bad
      USING ERRCODE = '23514';
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
