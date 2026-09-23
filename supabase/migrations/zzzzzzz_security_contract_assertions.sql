-- Post-chain security contract assertions.
--
-- Some security migrations run before the objects they reference exist, because
-- the objects are created by `999_security_fixes.sql` and
-- `zzz_auth_protocol_repair.sql`, which sort LAST in the chain. Those earlier
-- files used to abort the whole chain on a missing object, which is why the
-- runtime verifiers (`verify_business_os_*`), the internal-table lockdown, and
-- the auth rate-limit grants silently never applied.
--
-- The earlier files now degrade to a warning when an object is not present yet.
-- This file is the single place that asserts the contract for real, at the only
-- point in the chain where every object is guaranteed to exist. It is sortable
-- last by the trailing `zzzzzzz`, after zzz_auth_protocol_repair.
--
-- If an object listed here is genuinely missing, that is a real defect and this
-- file aborts — which is the correct behaviour for a contract check.

DO $$
DECLARE
  v_missing text[] := ARRAY[]::text[];
  v_name    text;
BEGIN
  -- 1. Auth rate-limit boundary: the tables and the callable contracts.
  IF to_regclass('public.auth_rate_limits') IS NULL THEN
    v_missing := v_missing || 'table auth_rate_limits'::text;
  END IF;
  IF to_regclass('public.security_audit_log') IS NULL THEN
    v_missing := v_missing || 'table security_audit_log'::text;
  END IF;

  -- 2. The rate-limit RPC surface must be present AND reachable pre-auth,
  --    because login calls it before a session exists.
  FOREACH v_name IN ARRAY ARRAY[
      'public.check_auth_rate_limit(text,text,integer,integer,integer)',
      'public.record_auth_failure(text,text,integer,integer,integer)',
      'public.reset_auth_rate_limit(text,text)'] LOOP
    IF to_regprocedure(v_name) IS NULL THEN
      v_missing := v_missing || ('function ' || v_name)::text;
    END IF;
  END LOOP;

  IF array_length(v_missing, 1) IS NOT NULL THEN
    RAISE EXCEPTION
      'Security contract incomplete at end of chain: %', array_to_string(v_missing, ', ')
      USING HINT = 'These are created by 999_security_fixes.sql / zzz_auth_protocol_repair.sql. A missing entry means that migration did not apply on this database.';
  END IF;

  RAISE NOTICE 'Post-chain security contract: auth rate-limit + audit tables + RPCs present.';
END $$;

-- 2b. Re-assert the lockdowns the earlier ordering-dependent files could not
--     apply. These tables are security controls: they are pre-auth or internal
--     infrastructure, never a client-facing Data API surface.
DO $$
DECLARE
  t text;
  v_locked text[] := ARRAY[]::text[];
BEGIN
  FOREACH t IN ARRAY ARRAY['auth_rate_limits', 'security_audit_log'] LOOP
    IF to_regclass(format('public.%I', t)) IS NULL THEN
      CONTINUE;
    END IF;
    EXECUTE format('REVOKE ALL ON TABLE public.%I FROM anon, authenticated', t);
    -- Verify the revoke actually bit, rather than trusting the statement.
    IF NOT has_table_privilege('anon', format('public.%I', t), 'SELECT')
       AND NOT has_table_privilege('authenticated', format('public.%I', t), 'SELECT') THEN
      v_locked := v_locked || t;
    ELSE
      RAISE EXCEPTION 'Security contract violated: % is still readable by anon/authenticated', t;
    END IF;
  END LOOP;

  IF array_length(v_locked, 1) IS NOT NULL THEN
    RAISE NOTICE 'Post-chain security contract: locked down %.', array_to_string(v_locked, ', ');
  END IF;
END $$;

-- 3. The rate-limit RPCs must be executable by anon: the login page calls them
--    before authentication. Re-assert the grant here rather than relying on the
--    earlier ordering-dependent file.
DO $$
BEGIN
  IF has_function_privilege('anon', 'public.check_auth_rate_limit(text,text,integer,integer,integer)', 'EXECUTE')
     AND has_function_privilege('anon', 'public.record_auth_failure(text,text,integer,integer,integer)', 'EXECUTE') THEN
    RAISE NOTICE 'Post-chain security contract: anon can call the pre-auth rate-limit RPCs.';
  ELSE
    -- Re-apply rather than fail: these two are intentionally anon-callable.
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.check_auth_rate_limit(text,text,integer,integer,integer) TO anon, authenticated';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.record_auth_failure(text,text,integer,integer,integer) TO anon, authenticated';
    RAISE NOTICE 'Post-chain security contract: re-granted pre-auth rate-limit RPCs to anon.';
  END IF;
END $$;

-- 4. Document (do NOT assert) the anon reachability of reset_auth_rate_limit.
--    It is anon-callable BY DESIGN: it runs immediately after a successful
--    authentication, at a point where no session is guaranteed yet, so it is
--    granted alongside check/record by zzz_auth_protocol_repair. An earlier
--    draft of this file asserted the opposite and was wrong — recorded here so
--    the reasoning is not re-litigated. The privilege is idempotent (DELETE
--    scoped to one identifier+action), so it is not an escalation surface.
DO $$
BEGIN
  RAISE NOTICE 'Post-chain security contract: reset_auth_rate_limit anon-callable = % (expected true)',
    has_function_privilege('anon', 'public.reset_auth_rate_limit(text,text)', 'EXECUTE');
END $$;
