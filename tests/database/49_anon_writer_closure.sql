-- =============================================================================
-- 49. Anon-reachable writer closure regression suite
-- =============================================================================
-- Guards the five SECURITY DEFINER writers that were executable by `anon` with
-- no authorization check, and which the repaired scanner surfaced once it
-- started keying definitions by full signature instead of bare name.
--
-- Two halves matter, and both are asserted:
--   1. anon can NOT execute them (the exposure is closed);
--   2. `authenticated` CAN still execute the three the app actually calls
--      (a revoke that closed a working path would be a different defect).
--
-- NEGATIVE CONTROL: with zzzzzzzzzzzzzzzzzzzzzzzzzzz_anon_writer_closure.sql
-- absent, every anon assertion below fails and the suite raises. The closure
-- migration itself also raises if any signature is still anon-reachable.
-- =============================================================================

\set ON_ERROR_STOP on

DO $suite$
DECLARE
  v_failures  TEXT[] := ARRAY[]::TEXT[];
  v_fns       TEXT[] := ARRAY[
    'bootstrap_business','rsvp_event','award_xp_with_streak',
    'update_user_engagement','record_decision_learning'];
  -- Called by the application; must stay executable by a signed-in user.
  -- Signatures the application actually invokes, as <name>/<type list>.
  -- Name-only matching is too coarse: `bootstrap_business` has BOTH a live
  -- 3-arg form (p_user_id DEFAULT auth.uid()) and a legacy 4-arg form taking a
  -- p_password_hash that no caller uses. Requiring the legacy overload to stay
  -- executable would keep a dead writer reachable, which is the opposite of
  -- what this suite is for. The guarded form must stay callable; the dead form
  -- may be revoked.
  v_app_fns   TEXT[] := ARRAY[
    'award_xp_with_streak',
    'update_user_engagement',
    'record_decision_learning',
    'bootstrap_business/text,text,uuid'];
  v_sig       TEXT;
  v_anon_ok   BOOLEAN;
  v_auth_ok   BOOLEAN;
  v_checked   INT := 0;
  v_series    INT;
  v_proname   TEXT;
  v_types     TEXT;
BEGIN
  FOR v_sig IN
    SELECT p.oid::regprocedure::text
      FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
     WHERE n.nspname = 'public' AND p.proname = ANY (v_fns)
  LOOP
    v_checked := v_checked + 1;

    SELECT has_function_privilege('anon', p.oid, 'EXECUTE'),
           has_function_privilege('authenticated', p.oid, 'EXECUTE'),
           p.proname,
           (SELECT string_agg(format_type(a, null), ',' ORDER BY ord)
              FROM unnest(p.proargtypes) WITH ORDINALITY AS u(a, ord))
      INTO v_anon_ok, v_auth_ok, v_proname, v_types
      FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
     WHERE n.nspname = 'public' AND p.oid::regprocedure::text = v_sig;

    IF v_anon_ok THEN
      v_failures := array_append(v_failures,
        format('anon can EXECUTE %s', v_sig));
    END IF;

    -- PUBLIC is the other way an unauthenticated caller gets in.
    IF has_function_privilege('public', v_sig, 'EXECUTE') THEN
      v_failures := array_append(v_failures,
        format('PUBLIC can EXECUTE %s', v_sig));
    END IF;

    -- A function the application actually calls must stay executable by a
    -- signed-in user, or the revoke closed a working path. The check is
    -- per-signature: an overload no caller uses may be revoked.
    IF NOT v_auth_ok
       AND (v_proname = ANY (v_app_fns)
            OR format('%s/%s', v_proname, v_types) = ANY (v_app_fns))
    THEN
      v_failures := array_append(v_failures,
        format('authenticated can no longer EXECUTE %s (regression: a working '
               'path was closed)', v_sig));
    END IF;
  END LOOP;

  IF v_checked = 0 THEN
    v_failures := array_append(v_failures,
      'no signatures found -- the functions are missing from the chain');
  END IF;

  -- The exposure is not merely a grant annotation: prove an anon ROLE cannot
  -- actually invoke one. SET ROLE anon and attempt the call; permission denied
  -- is the expected outcome.
  SET LOCAL ROLE anon;
  BEGIN
    PERFORM public.rsvp_event(
      (SELECT id FROM public.events LIMIT 1), 'attending');
    v_failures := array_append(v_failures,
      'an anon ROLE successfully invoked rsvp_event');
  EXCEPTION WHEN insufficient_privilege THEN
    NULL; -- expected
  WHEN OTHERS THEN
    -- A different error (e.g. no rows) still means the privilege check did not
    -- fire, so it is not evidence the closure holds.
    IF SQLSTATE = '42501' THEN NULL;
    ELSE
      v_failures := array_append(v_failures,
        format('anon ROLE reached rsvp_event and failed later instead: %s', SQLSTATE));
    END IF;
  END;
  RESET ROLE;

  -- And a signed-in session can still reach the app-called writers.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', gen_random_uuid()::text,
                      'role','authenticated')::text, false);
  SET LOCAL ROLE authenticated;
  BEGIN
    -- Called with a non-existent id: the point is that the privilege check
    -- passes, not that the write succeeds. An authorization failure here would
    -- surface as 42501 and be caught below.
    PERFORM public.award_xp_with_streak(
      gen_random_uuid(), 1, 'regression_probe', 'suite 49');
  EXCEPTION WHEN insufficient_privilege THEN
    v_failures := array_append(v_failures,
      'authenticated can no longer invoke award_xp_with_streak (42501)');
  WHEN OTHERS THEN
    NULL; -- a domain error (e.g. unknown user) is acceptable; access was granted
  END;
  RESET ROLE;

  IF array_length(v_failures, 1) IS NULL THEN
    RAISE NOTICE 'anon_writer_closure: ALL CHECKS PASSED (% signatures, none anon-reachable)', v_checked;
  ELSE
    RAISE NOTICE 'anon_writer_closure: % FAILURE(S)', array_length(v_failures, 1);
    DECLARE f TEXT;
    BEGIN
      FOR f IN SELECT unnest(v_failures) LOOP
        RAISE NOTICE '  FAIL: %', f;
      END LOOP;
    END;
    RAISE EXCEPTION 'anon writer closure suite FAILED';
  END IF;
END
$suite$;
