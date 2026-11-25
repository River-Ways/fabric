-- Regression: the payment settlement RPCs and the other functions whose own
-- migration revoked browser access must actually be unreachable by `anon` and
-- `authenticated` once the WHOLE migration chain has been replayed.
--
-- This is the test that would have caught the defect. The per-migration checks
-- all passed; the exposure only existed after 998_create_all_missing_tables.sql
-- re-granted EXECUTE on every function in the schema, and after later
-- migrations added overloads of already-revoked names.
--
-- It asserts three things:
--   1. catalog privileges   -- has_function_privilege is false for browser roles
--   2. behavioural denial   -- an actual SET ROLE + call is refused (a catalog
--                              check alone cannot prove the call is blocked)
--   3. service_role intact  -- the trusted server path still works
DO $$
DECLARE
  v_paystack TEXT := 'public.settle_verified_paystack_payment(text,bigint,bigint,text,timestamptz,jsonb)';
  v_paddle    TEXT := 'public.settle_verified_paddle_subscription(text,text,bigint,bigint,bigint,bigint,timestamptz,text,text,timestamptz)';
  v_lifecycle TEXT := 'public.apply_verified_paddle_lifecycle(uuid,text,text,boolean,timestamptz,timestamptz,timestamptz)';
  v_role      TEXT;
  v_denied    BOOLEAN;
BEGIN
  -- 1. Catalog privileges: no browser role may execute the payment surface.
  FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated'] LOOP
    IF has_function_privilege(v_role, v_paystack, 'EXECUTE') THEN
      RAISE EXCEPTION 'FAIL: % can execute settle_verified_paystack_payment', v_role;
    END IF;
    IF has_function_privilege(v_role, v_paddle, 'EXECUTE') THEN
      RAISE EXCEPTION 'FAIL: % can execute settle_verified_paddle_subscription', v_role;
    END IF;
    IF has_function_privilege(v_role, v_lifecycle, 'EXECUTE') THEN
      RAISE EXCEPTION 'FAIL: % can execute apply_verified_paddle_lifecycle', v_role;
    END IF;
  END LOOP;

  -- 3. service_role keeps the grant: the server path must not be collateral.
  IF NOT has_function_privilege('service_role', v_paystack, 'EXECUTE')
     OR NOT has_function_privilege('service_role', v_paddle, 'EXECUTE')
     OR NOT has_function_privilege('service_role', v_lifecycle, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: service_role lost a settlement RPC grant';
  END IF;

  -- 2. Behavioural denial: actually attempt the call as each browser role.
  -- A catalog check can be satisfied while a role still inherits access through
  -- PUBLIC, so the call itself must be refused.
  FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated'] LOOP
    v_denied := FALSE;
    BEGIN
      EXECUTE format('SET LOCAL ROLE %I', v_role);
      PERFORM public.settle_verified_paystack_payment(
        'privilege-closure-probe', 100, 100, 'NGN', NOW(), '{}'::jsonb);
      EXECUTE 'RESET ROLE';
    EXCEPTION
      WHEN insufficient_privilege THEN
        v_denied := TRUE;
        EXECUTE 'RESET ROLE';
      WHEN OTHERS THEN
        -- Any other error means the call was permitted far enough to reach the
        -- function body, which is itself the failure we are guarding against.
        EXECUTE 'RESET ROLE';
        RAISE EXCEPTION 'FAIL: % reached the settlement body (%). Permission must be denied before execution.',
          v_role, SQLERRM;
    END;
    IF NOT v_denied THEN
      RAISE EXCEPTION 'FAIL: % executed settle_verified_paystack_payment', v_role;
    END IF;
  END LOOP;

  -- The overload escape: a signature-specific REVOKE does not cover a later
  -- overload, so every overload of a revoked name must be checked.
  IF has_function_privilege('anon', 'public.get_trial_balance(integer,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon can execute the get_trial_balance(integer,integer) overload';
  END IF;
  IF has_function_privilege('anon', 'public.get_trial_balance(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon can execute get_trial_balance(uuid)';
  END IF;
  IF has_function_privilege('anon', 'public.create_meeting(uuid,text,timestamptz,timestamptz,text,text,text,uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.create_meeting(uuid,text,timestamptz,timestamptz,text,text,text,uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon can execute a create_meeting overload';
  END IF;

  RAISE NOTICE 'PASS: settlement RPCs and revoked functions unreachable by browser roles; service_role preserved';
END;
$$;
