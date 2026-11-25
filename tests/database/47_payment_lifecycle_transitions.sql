-- Payment lifecycle: state-machine enforcement + webhook idempotency.
--
-- The webhook edge function already implements signature verification, provider
-- re-verification, fee-aware amount checks and a compare-and-set claim. What
-- this file proves is the DATABASE-side guarantee those depend on: that an
-- illegal transition is impossible even if the application logic is bypassed,
-- and that the idempotency key really is unique.
--
-- Run in the disposable database created by scripts/verify-local-ci.sh after the
-- full migration chain has been applied.

BEGIN;

DO $payment$
DECLARE
  v_biz UUID;
  v_org UUID;
  v_tx UUID;
  v_ok BOOLEAN;
BEGIN
  -- Self-contained fixture: the suite must not depend on rows another suite
  -- happened to leave behind.
  INSERT INTO public.organizations (name) VALUES ('payment-lifecycle-org')
    RETURNING id INTO v_org;
  INSERT INTO public.businesses (name, organization_id)
    VALUES ('payment-lifecycle-fixture', v_org) RETURNING id INTO v_biz;

  -- 1. A fresh ledger row starts pending.
  INSERT INTO public.payment_transactions
    (business_id, provider, provider_reference, kind, amount_cents, currency, status)
    VALUES (v_biz, 'paystack', 'lifecycle-' || gen_random_uuid(), 'subscription_checkout',
            1500000, 'NGN', 'pending')
    RETURNING id INTO v_tx;

  -- 2. Legal: pending -> processing.
  UPDATE public.payment_transactions SET status = 'processing' WHERE id = v_tx;
  RAISE NOTICE 'PASS: pending -> processing allowed';

  -- 3. Illegal: processing -> refunded (money cannot be refunded before it settles).
  v_ok := FALSE;
  BEGIN
    UPDATE public.payment_transactions SET status = 'refunded' WHERE id = v_tx;
  EXCEPTION WHEN check_violation THEN
    v_ok := TRUE;
  END;
  IF NOT v_ok THEN
    RAISE EXCEPTION 'FAIL: processing -> refunded must be rejected (unsettled refund)';
  END IF;
  RAISE NOTICE 'PASS: processing -> refunded rejected';

  -- 4. Legal: processing -> success.
  UPDATE public.payment_transactions SET status = 'success' WHERE id = v_tx;

  -- 5. Illegal: success -> pending (re-opening a settled payment is how a
  --    double-credit would be manufactured).
  v_ok := FALSE;
  BEGIN
    UPDATE public.payment_transactions SET status = 'pending' WHERE id = v_tx;
  EXCEPTION WHEN check_violation THEN
    v_ok := TRUE;
  END;
  IF NOT v_ok THEN
    RAISE EXCEPTION 'FAIL: success -> pending must be rejected';
  END IF;
  RAISE NOTICE 'PASS: success -> pending rejected';

  -- 6. Illegal: success -> failed.
  v_ok := FALSE;
  BEGIN
    UPDATE public.payment_transactions SET status = 'failed' WHERE id = v_tx;
  EXCEPTION WHEN check_violation THEN
    v_ok := TRUE;
  END;
  IF NOT v_ok THEN
    RAISE EXCEPTION 'FAIL: success -> failed must be rejected';
  END IF;
  RAISE NOTICE 'PASS: success -> failed rejected';

  -- 7. Legal: success -> refunded is the only exit from a settled payment.
  UPDATE public.payment_transactions SET status = 'refunded' WHERE id = v_tx;
  RAISE NOTICE 'PASS: success -> refunded allowed';

  -- 8. A no-op update is not a transition and must not raise.
  UPDATE public.payment_transactions SET status = 'refunded' WHERE id = v_tx;
  RAISE NOTICE 'PASS: same-status update allowed';

  -- 9. Idempotency: the webhook's uniqueness key is real, so a replayed
  --    delivery cannot create a second event row.
  INSERT INTO public.payment_webhook_events (provider, event_id, event_type, payload)
    VALUES ('paystack', 'evt-dup-1', 'charge.success', '{}'::jsonb);
  v_ok := FALSE;
  BEGIN
    INSERT INTO public.payment_webhook_events (provider, event_id, event_type, payload)
      VALUES ('paystack', 'evt-dup-1', 'charge.success', '{}'::jsonb);
  EXCEPTION WHEN unique_violation THEN
    v_ok := TRUE;
  END;
  IF NOT v_ok THEN
    RAISE EXCEPTION 'FAIL: a replayed (provider, event_id) must be rejected as a duplicate';
  END IF;
  RAISE NOTICE 'PASS: duplicate webhook event rejected';

  -- 10. The same event_id under a DIFFERENT provider is a distinct event.
  INSERT INTO public.payment_webhook_events (provider, event_id, event_type, payload)
    VALUES ('resend', 'evt-dup-1', 'email.delivered', '{}'::jsonb);
  RAISE NOTICE 'PASS: same event_id across providers is distinct';
END
$payment$;

ROLLBACK;
