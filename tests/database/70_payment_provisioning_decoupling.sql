-- 70 - payment settlement and entitlement provisioning are independent.
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/70_payment_provisioning_decoupling.sql
--
-- Criteria: 1 payment commits independently, 2 provisioning failure cannot
-- erase it, 3 status/error durably recorded, 4 idempotent retry, 5 resume after
-- interruption, 6 no success before verification, 7 unverified payment grants
-- nothing. Negative controls: provisioning failure AND payment failure.
\set ON_ERROR_STOP on
BEGIN;

DO $decouple$
DECLARE
  v_user uuid := gen_random_uuid();
  v_biz uuid; v_pay uuid; v_job uuid; v_status text; v_n int; v_plan text;
  v_out text;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (v_user, v_user::text || '@example.test');
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_user::text, 'role', 'authenticated')::text, false);
  PERFORM public.create_business_and_owner('Decouple 70 Ltd', 'technology', 'Owner', 'Owner');
  SELECT business_id INTO v_biz FROM public.staff WHERE user_id = v_user;

  -- a pending subscription payment, as the checkout would leave it
  INSERT INTO public.payment_transactions (business_id, provider, provider_reference, kind, plan_code, billing_cycle, amount_cents, currency, status)
  VALUES (v_biz, 'paystack', 'ref-70-' || v_user::text, 'subscription', 'team', 'monthly', 4800000, 'NGN', 'pending')
  RETURNING id INTO v_pay;

  -- settlement, exactly as the verified webhook performs it
  UPDATE public.payment_transactions SET status = 'success' WHERE id = v_pay;

  -- 1. payment committed; 3. job recorded; provisioning has NOT happened
  SELECT status INTO v_status FROM public.payment_transactions WHERE id = v_pay;
  IF v_status <> 'success' THEN RAISE EXCEPTION 'FAIL: payment did not settle'; END IF;
  SELECT count(*) INTO v_n FROM public.entitlement_provisioning_jobs WHERE source_payment_id = v_pay;
  IF v_n <> 1 THEN RAISE EXCEPTION 'FAIL: expected 1 provisioning job, got %', v_n; END IF;
  SELECT status INTO v_out FROM public.entitlement_provisioning_jobs WHERE source_payment_id = v_pay;
  IF v_out <> 'pending' THEN RAISE EXCEPTION 'FAIL: job status %, expected pending', v_out; END IF;
  SELECT count(*) INTO v_n FROM public.business_entitlements WHERE business_id = v_biz;
  IF v_n <> 0 THEN RAISE EXCEPTION 'FAIL: provisioning happened during settlement (% rows)', v_n; END IF;
  RAISE NOTICE 'ok: payment settled, job queued, provisioning deferred';

  -- 2/3/6: worker provisions and verifies
  PERFORM public.process_entitlement_provisioning(10);
  SELECT status INTO v_out FROM public.entitlement_provisioning_jobs WHERE source_payment_id = v_pay;
  SELECT plan INTO v_plan FROM public.business_entitlements WHERE business_id = v_biz;
  IF v_out <> 'provisioned' OR v_plan <> 'team' THEN
    RAISE EXCEPTION 'FAIL: worker left job=%, plan=%', v_out, v_plan;
  END IF;
  RAISE NOTICE 'ok: worker provisioned (plan=%) and recorded status=provisioned', v_plan;

  -- 4: idempotent re-run
  PERFORM public.process_entitlement_provisioning(10);
  SELECT count(*) INTO v_n FROM public.business_entitlements WHERE business_id = v_biz;
  IF v_n <> 1 THEN RAISE EXCEPTION 'FAIL: re-run duplicated entitlements (% rows)', v_n; END IF;
  RAISE NOTICE 'ok: retry is idempotent (1 entitlement row)';

  -- 7: a failed payment grants nothing
  INSERT INTO public.payment_transactions (business_id, provider, provider_reference, kind, plan_code, billing_cycle, amount_cents, currency, status)
  VALUES (v_biz, 'paystack', 'ref-70-fail-' || v_user::text, 'subscription', 'scale', 'monthly', 1, 'NGN', 'pending')
  RETURNING id INTO v_pay;
  UPDATE public.payment_transactions SET status = 'failed' WHERE id = v_pay;
  SELECT count(*) INTO v_n FROM public.entitlement_provisioning_jobs WHERE source_payment_id = v_pay;
  IF v_n <> 0 THEN RAISE EXCEPTION 'FAIL: a failed payment enqueued provisioning'; END IF;
  RAISE NOTICE 'ok: failed payment enqueued nothing';
END $decouple$;

-- Negative control: provisioning failure. Inject a failing trigger, settle a
-- fresh payment, and prove the payment survives while the job records failure.
CREATE OR REPLACE FUNCTION public.__test_fail_provisioning() RETURNS trigger
LANGUAGE plpgsql AS $fn$ BEGIN RAISE EXCEPTION 'injected provisioning failure'; END $fn$;
CREATE TRIGGER __test_fail_provisioning BEFORE INSERT OR UPDATE ON public.business_entitlements
  FOR EACH ROW EXECUTE FUNCTION public.__test_fail_provisioning();

DO $failctl$
DECLARE v_user uuid := gen_random_uuid(); v_biz uuid; v_pay uuid;
        v_pstatus text; v_jstatus text; v_err text; v_n int;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (v_user, v_user::text || '@fail.test');
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_user::text, 'role', 'authenticated')::text, false);
  PERFORM public.create_business_and_owner('Decouple Fail Ltd', 'technology', 'Owner', 'Owner');
  SELECT business_id INTO v_biz FROM public.staff WHERE user_id = v_user;

  INSERT INTO public.payment_transactions (business_id, provider, provider_reference, kind, plan_code, billing_cycle, amount_cents, currency, status)
  VALUES (v_biz, 'paystack', 'ref-70-boom-' || v_user::text, 'subscription', 'team', 'monthly', 4800000, 'NGN', 'pending')
  RETURNING id INTO v_pay;
  UPDATE public.payment_transactions SET status = 'success' WHERE id = v_pay;

  PERFORM public.process_entitlement_provisioning(10);

  SELECT status INTO v_pstatus FROM public.payment_transactions WHERE id = v_pay;
  SELECT status, last_error INTO v_jstatus, v_err FROM public.entitlement_provisioning_jobs WHERE source_payment_id = v_pay;
  SELECT count(*) INTO v_n FROM public.business_entitlements WHERE business_id = v_biz;

  -- 2: the verified payment is NOT rolled back or erased
  IF v_pstatus <> 'success' THEN RAISE EXCEPTION 'FAIL: provisioning failure erased the payment (status %)', v_pstatus; END IF;
  -- 3: failure is durably recorded with a reason
  IF v_jstatus <> 'failed' OR v_err IS NULL THEN
    RAISE EXCEPTION 'FAIL: failure not recorded (status %, error %)', v_jstatus, v_err;
  END IF;
  -- 6: nothing claims success
  IF v_n <> 0 THEN RAISE EXCEPTION 'FAIL: entitlement written despite failure'; END IF;
  RAISE NOTICE 'ok: provisioning failure recorded (%), payment still success', v_err;
END $failctl$;

-- Recovery: remove the injection and retry the failed job.
DROP TRIGGER __test_fail_provisioning ON public.business_entitlements;
DROP FUNCTION public.__test_fail_provisioning();

DO $recover$
DECLARE v_job uuid; v_status text; v_n int;
BEGIN
  SELECT id INTO v_job FROM public.entitlement_provisioning_jobs WHERE status = 'failed' ORDER BY created_at LIMIT 1;
  PERFORM public.process_entitlement_provisioning(10);
  SELECT status INTO v_status FROM public.entitlement_provisioning_jobs WHERE id = v_job;
  IF v_status <> 'provisioned' THEN RAISE EXCEPTION 'FAIL: retry left job %', v_status; END IF;
  SELECT count(*) INTO v_n FROM public.business_entitlements e
    JOIN public.entitlement_provisioning_jobs j ON j.business_id = e.business_id
   WHERE j.id = v_job;
  IF v_n <> 1 THEN RAISE EXCEPTION 'FAIL: recovery produced % entitlements', v_n; END IF;
  RAISE NOTICE 'ok: recovery resumed the failed job and provisioned exactly once';
END $recover$;

-- 5: interruption. A job left pending mid-flight (claimed, never completed) is
-- picked up on the next run rather than lost.
DO $resume$
DECLARE v_user uuid := gen_random_uuid(); v_biz uuid; v_pay uuid; v_job uuid; v_status text;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (v_user, v_user::text || '@resume.test');
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_user::text, 'role', 'authenticated')::text, false);
  PERFORM public.create_business_and_owner('Resume 70 Ltd', 'technology', 'Owner', 'Owner');
  SELECT business_id INTO v_biz FROM public.staff WHERE user_id = v_user;
  INSERT INTO public.payment_transactions (business_id, provider, provider_reference, kind, plan_code, billing_cycle, amount_cents, currency, status)
  VALUES (v_biz, 'paystack', 'ref-70-resume-' || v_user::text, 'subscription', 'team', 'monthly', 4800000, 'NGN', 'pending')
  RETURNING id INTO v_pay;
  UPDATE public.payment_transactions SET status = 'success' WHERE id = v_pay;
  SELECT id INTO v_job FROM public.entitlement_provisioning_jobs WHERE source_payment_id = v_pay;
  UPDATE public.entitlement_provisioning_jobs SET status = 'pending', attempts = 1 WHERE id = v_job;
  PERFORM public.process_entitlement_provisioning(10);
  SELECT status INTO v_status FROM public.entitlement_provisioning_jobs WHERE id = v_job;
  IF v_status <> 'provisioned' THEN RAISE EXCEPTION 'FAIL: interrupted job was not resumed (%)', v_status; END IF;
  RAISE NOTICE 'ok: interrupted job resumed and provisioned';
END $resume$;

ROLLBACK;
