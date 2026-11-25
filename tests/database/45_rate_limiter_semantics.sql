-- Regression: the request limiters must be atomic, correctly bounded, isolated
-- per key, and must never be weakenable by the caller's own arguments.
--
-- These assertions encode behaviour that was verified adversarially before this
-- file existed (concurrent over-consumption, caller-supplied thresholds, key
-- isolation, lockout floor/ceiling). They exist so a future edit to either
-- function cannot silently remove a property that abuse protection depends on.
--
-- Run in the disposable database created by scripts/verify-local-ci.sh, after
-- the full migration chain has been applied.

BEGIN;

DO $semantics$
DECLARE
  r RECORD;
  v_row RECORD;
  v_id TEXT := 'limiter-semantics-' || gen_random_uuid()::TEXT;
  v_other TEXT := 'limiter-other-' || gen_random_uuid()::TEXT;
  i INT;
BEGIN
  -- 1. Fixed-window counter: attempts accumulate and the threshold is inclusive.
  FOR i IN 1..4 LOOP
    SELECT * INTO r FROM public.consume_auth_rate_limit(v_id, 'passkey_login', 5, 300, 900);
    IF r.allowed IS DISTINCT FROM TRUE OR r.attempts <> i THEN
      RAISE EXCEPTION 'FAIL: call % should be allowed with attempts=%, got allowed=% attempts=%', i, i, r.allowed, r.attempts;
    END IF;
  END LOOP;

  SELECT * INTO r FROM public.consume_auth_rate_limit(v_id, 'passkey_login', 5, 300, 900);
  IF r.allowed IS DISTINCT FROM FALSE OR r.attempts <> 5 THEN
    RAISE EXCEPTION 'FAIL: fifth call must lock out at threshold, got allowed=% attempts=%', r.allowed, r.attempts;
  END IF;
  IF r.retry_after IS NULL OR r.retry_after <= 0 THEN
    RAISE EXCEPTION 'FAIL: a locked-out caller must be told when to retry, got retry_after=%', r.retry_after;
  END IF;

  -- 2. A locked-out key stays locked out; repeated calls never accumulate credit.
  FOR i IN 1..3 LOOP
    SELECT * INTO r FROM public.consume_auth_rate_limit(v_id, 'passkey_login', 5, 300, 900);
    IF r.allowed IS DISTINCT FROM FALSE OR r.attempts <> 5 THEN
      RAISE EXCEPTION 'FAIL: lockout must be preserved on repeat call %, got allowed=% attempts=%', i, r.allowed, r.attempts;
    END IF;
  END LOOP;

  -- 3. A different key is unaffected: no cross-key consumption.
  SELECT * INTO r FROM public.consume_auth_rate_limit(v_other, 'passkey_login', 5, 300, 900);
  IF r.allowed IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'FAIL: an unrelated key must not be affected by another key''s lockout';
  END IF;

  -- 4. The window resets to a single consumed token, not to a full burst.
  UPDATE public.auth_rate_limits
     SET locked_until = now() - interval '1 second',
         last_attempted_at = now() - interval '400 seconds'
   WHERE identifier = v_id AND action = 'passkey_login';

  SELECT * INTO r FROM public.consume_auth_rate_limit(v_id, 'passkey_login', 5, 300, 900);
  SELECT attempts, locked_until INTO v_row FROM public.auth_rate_limits WHERE identifier = v_id AND action = 'passkey_login';
  IF r.allowed IS DISTINCT FROM TRUE OR v_row.attempts <> 1 OR v_row.locked_until IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: after the window elapses the counter must reset to 1 and clear the lockout, got allowed=% attempts=% locked=%', r.allowed, v_row.attempts, v_row.locked_until;
  END IF;

  DELETE FROM public.auth_rate_limits WHERE identifier IN (v_id, v_other);

  -- 5. Caller-supplied thresholds are clamped server-side. The clamp is
  --    observable through the lockout window: the caller asks for 1s and the
  --    server enforces its 30s floor, so a caller cannot buy a shorter lockout.
  --    An absurd max_attempts must not be interpreted as an immediate lockout.
  DELETE FROM public.auth_rate_limits WHERE identifier = v_other;
  SELECT * INTO r FROM public.consume_auth_rate_limit(v_other, 'passkey_login', 100000, 1, 1);
  IF r.allowed IS DISTINCT FROM TRUE OR r.attempts <> 1 THEN
    RAISE EXCEPTION 'FAIL: an absurd max_attempts must not lock the caller out immediately (attempts=%)', r.attempts;
  END IF;

  DELETE FROM public.auth_rate_limits WHERE identifier = v_other;
  PERFORM public.consume_auth_rate_limit(v_other, 'passkey_login', 1, 300, 1);
  SELECT locked_until, last_attempted_at INTO v_row
    FROM public.auth_rate_limits WHERE identifier = v_other AND action = 'passkey_login';
  IF v_row.locked_until IS NULL
     OR round(EXTRACT(EPOCH FROM (v_row.locked_until - v_row.last_attempted_at))) <> 30 THEN
    RAISE EXCEPTION 'FAIL: a requested 1s lockout must be raised to the 30s server floor, got %', v_row.locked_until;
  END IF;

  DELETE FROM public.auth_rate_limits WHERE identifier = v_other;
  PERFORM public.consume_auth_rate_limit(v_other, 'passkey_login', 1, 300, 999999);
  SELECT locked_until, last_attempted_at INTO v_row
    FROM public.auth_rate_limits WHERE identifier = v_other AND action = 'passkey_login';
  IF round(EXTRACT(EPOCH FROM (v_row.locked_until - v_row.last_attempted_at))) <> 86400 THEN
    RAISE EXCEPTION 'FAIL: lockout must be clamped to the server ceiling of 86400s, got %', v_row.locked_until;
  END IF;

  -- 6. Invalid input is denied, never treated as an unlimited allowance.
  SELECT * INTO r FROM public.consume_auth_rate_limit(v_other, 'not_a_real_action', 5, 300, 900);
  IF r.allowed IS DISTINCT FROM FALSE THEN
    RAISE EXCEPTION 'FAIL: an unknown action must be denied';
  END IF;
  SELECT * INTO r FROM public.consume_auth_rate_limit('', 'passkey_login', 5, 300, 900);
  IF r.allowed IS DISTINCT FROM FALSE THEN
    RAISE EXCEPTION 'FAIL: an empty identifier must be denied';
  END IF;

  DELETE FROM public.auth_rate_limits WHERE identifier IN (v_id, v_other);

  RAISE NOTICE 'PASS: limiter semantics — threshold, lockout, reset, clamping and key isolation';
END
$semantics$;

-- The webhook/edge limiter shares the same table but is a boolean gate. It must
-- bound outbound dispatch per key without affecting other keys.
DO $edge_limiter$
DECLARE
  allowed BOOLEAN;
  v_a TEXT := 'edge-a-' || gen_random_uuid()::TEXT;
  v_b TEXT := 'edge-b-' || gen_random_uuid()::TEXT;
BEGIN
  allowed := public.check_edge_rate_limit(v_a, 'webhook_dispatch', 1, 60);
  IF allowed IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'FAIL: first dispatch for a key must be allowed';
  END IF;

  allowed := public.check_edge_rate_limit(v_a, 'webhook_dispatch', 1, 60);
  IF allowed IS DISTINCT FROM FALSE THEN
    RAISE EXCEPTION 'FAIL: dispatch beyond the threshold must be denied';
  END IF;

  allowed := public.check_edge_rate_limit(v_b, 'webhook_dispatch', 1, 60);
  IF allowed IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'FAIL: a different key must have its own allowance';
  END IF;

  -- Invalid arguments deny rather than silently allowing.
  IF public.check_edge_rate_limit('', 'webhook_dispatch', 10, 60) IS DISTINCT FROM FALSE THEN
    RAISE EXCEPTION 'FAIL: an empty identifier must deny';
  END IF;
  IF public.check_edge_rate_limit(v_a, 'webhook_dispatch', 0, 60) IS DISTINCT FROM FALSE THEN
    RAISE EXCEPTION 'FAIL: a non-positive max_attempts must deny';
  END IF;

  DELETE FROM public.auth_rate_limits WHERE identifier IN (v_a, v_b);

  RAISE NOTICE 'PASS: edge limiter — per-key bounding, denial on invalid input';
END
$edge_limiter$;

-- The payment checkout limiter is a trigger on the ledger. It must bound
-- checkout creation while leaving provider settlement writes unthrottled —
-- throttling settlement would strand real customer payments.
DO $payment_limiter$
DECLARE
  v_org UUID := gen_random_uuid();
  v_biz UUID := gen_random_uuid();
  v_ok INT := 0;
  v_blocked INT := 0;
  i INT;
BEGIN
  INSERT INTO public.organizations (id, name) VALUES (v_org, 'Limiter Test Org');
  INSERT INTO public.businesses (id, name, organization_id) VALUES (v_biz, 'Limiter Test Biz', v_org);

  FOR i IN 1..14 LOOP
    BEGIN
      INSERT INTO public.payment_transactions (business_id, provider_reference, kind, amount_cents, status)
      VALUES (v_biz, 'lim-' || i || '-' || gen_random_uuid(), 'subscription_checkout', 1500000, 'pending');
      v_ok := v_ok + 1;
    EXCEPTION WHEN OTHERS THEN
      v_blocked := v_blocked + 1;
    END;
  END LOOP;

  IF v_ok <> 10 OR v_blocked <> 4 THEN
    RAISE EXCEPTION 'FAIL: checkout limiter must allow exactly 10 and block 4, got ok=% blocked=%', v_ok, v_blocked;
  END IF;

  -- Settlement writes are provider-driven and must never be throttled.
  FOR i IN 1..5 LOOP
    INSERT INTO public.payment_transactions (business_id, provider_reference, kind, amount_cents, status)
    VALUES (v_biz, 'set-' || i || '-' || gen_random_uuid(), 'subscription_payment', 1500000, 'pending');
  END LOOP;

  DELETE FROM public.payment_transactions WHERE business_id = v_biz;
  DELETE FROM public.businesses WHERE id = v_biz;
  DELETE FROM public.organizations WHERE id = v_org;

  RAISE NOTICE 'PASS: payment checkout limiter — bounded checkouts, settlement never throttled';
END
$payment_limiter$;

ROLLBACK;
