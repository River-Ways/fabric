-- Regression: the pre-auth brute-force limiter.
--
-- This is the application-owned control for login/signup/password-reset. It was
-- added because a live measurement showed 39 consecutive failed password grants
-- returning 400 and zero 429 — Supabase's default limits throttle verification
-- EMAIL volume, not password attempts.
--
-- Properties this file locks down, each of which is a security decision:
--   1. It counts FAILED attempts and refuses at the threshold.
--   2. It is NOT keyable on an email — the key is an opaque IP fingerprint. A
--      caller-supplied identity must never be able to lock a chosen account.
--   3. It is unreachable from a browser (service_role only). A browser-callable
--      version is itself the lockout DoS the lockdown migration removed.
--   4. Thresholds are clamped server-side, so a caller cannot widen them.
--   5. Action namespaces are isolated from the passkey limiter.
--
-- Run in the disposable database created by scripts/verify-local-ci.sh, after
-- the full migration chain has been applied.

BEGIN;

DO $bruteforce$
DECLARE
  r RECORD;
  v_ip TEXT := 'auth-ip-v1:' || encode(gen_random_bytes(16), 'hex');
  v_other TEXT := 'auth-ip-v1:' || encode(gen_random_bytes(16), 'hex');
  i INT;
BEGIN
  -- 1. Exactly p_max_attempts attempts are permitted; the next is refused.
  --    This matches check_edge_rate_limit's convention (refuse once the count
  --    EXCEEDS the maximum), so both limiters behave identically at the boundary.
  FOR i IN 1..5 LOOP
    SELECT * INTO r FROM public.consume_auth_attempt_limit(v_ip, 'auth_login', 5, 300, 900);
    IF r.allowed IS DISTINCT FROM TRUE OR r.attempts <> i THEN
      RAISE EXCEPTION 'FAIL: attempt % of 5 should be allowed with attempts=%, got allowed=% attempts=%', i, i, r.allowed, r.attempts;
    END IF;
  END LOOP;

  SELECT * INTO r FROM public.consume_auth_attempt_limit(v_ip, 'auth_login', 5, 300, 900);
  IF r.allowed IS DISTINCT FROM FALSE THEN
    RAISE EXCEPTION 'FAIL: the sixth attempt must be refused at a threshold of 5, got allowed=%', r.allowed;
  END IF;
  IF r.retry_after IS NULL OR r.retry_after <= 0 THEN
    RAISE EXCEPTION 'FAIL: a refused attempt must carry retry timing, got retry_after=%', r.retry_after;
  END IF;
  IF r.retry_after > 900 THEN
    RAISE EXCEPTION 'FAIL: retry_after must not exceed the configured lockout, got %', r.retry_after;
  END IF;

  -- 2. A locked-out key stays locked out; repeats never accrue credit.
  FOR i IN 1..3 LOOP
    SELECT * INTO r FROM public.consume_auth_attempt_limit(v_ip, 'auth_login', 5, 300, 900);
    IF r.allowed IS DISTINCT FROM FALSE THEN
      RAISE EXCEPTION 'FAIL: lockout must persist on repeat call %, got allowed=%', i, r.allowed;
    END IF;
  END LOOP;

  -- 3. Per-key isolation: one IP being locked out must not affect another.
  SELECT * INTO r FROM public.consume_auth_attempt_limit(v_other, 'auth_login', 5, 300, 900);
  IF r.allowed IS DISTINCT FROM TRUE OR r.attempts <> 1 THEN
    RAISE EXCEPTION 'FAIL: a different key must have its own allowance, got allowed=% attempts=%', r.allowed, r.attempts;
  END IF;

  -- 4. Action isolation: the auth counter must not consume the passkey counter.
  SELECT * INTO r FROM public.consume_auth_rate_limit(v_ip, 'passkey_login', 5, 300, 900);
  IF r.allowed IS DISTINCT FROM TRUE OR r.attempts <> 1 THEN
    RAISE EXCEPTION 'FAIL: auth_login and passkey_login must not share a counter, got allowed=% attempts=%', r.allowed, r.attempts;
  END IF;

  -- 5. Server-side clamping: a caller cannot widen the limit by asking for an
  --    absurd threshold. 100000 must be clamped down to the 100 ceiling, so a
  --    fresh key is exhausted by attempt 101 rather than 100001.
  -- auth_password_reset is a fresh counter for v_other, so this starts at 1.
  SELECT * INTO r FROM public.consume_auth_attempt_limit(v_other, 'auth_password_reset', 100000, 3600, 3600);
  FOR i IN 1..99 LOOP
    SELECT * INTO r FROM public.consume_auth_attempt_limit(v_other, 'auth_password_reset', 100000, 3600, 3600);
  END LOOP;
  IF r.allowed IS DISTINCT FROM TRUE OR r.attempts <> 100 THEN
    RAISE EXCEPTION 'FAIL: a clamped threshold of 100 must permit the 100th attempt, got allowed=% attempts=%', r.allowed, r.attempts;
  END IF;
  SELECT * INTO r FROM public.consume_auth_attempt_limit(v_other, 'auth_password_reset', 100000, 3600, 3600);
  IF r.allowed IS DISTINCT FROM FALSE THEN
    RAISE EXCEPTION 'FAIL: a caller-supplied threshold of 100000 must be clamped to 100 — attempt 101 must be refused, got allowed=%', r.allowed;
  END IF;

  -- 6. Invalid input fails CLOSED: an unidentifiable caller is never unlimited.
  SELECT * INTO r FROM public.consume_auth_attempt_limit('', 'auth_login', 5, 300, 900);
  IF r.allowed IS DISTINCT FROM FALSE THEN
    RAISE EXCEPTION 'FAIL: an empty identifier must be refused, got allowed=%', r.allowed;
  END IF;
  SELECT * INTO r FROM public.consume_auth_attempt_limit(v_ip, 'not_an_action', 5, 300, 900);
  IF r.allowed IS DISTINCT FROM FALSE THEN
    RAISE EXCEPTION 'FAIL: an unknown action must be refused, got allowed=%', r.allowed;
  END IF;

  -- 7. auth_password_reset is a recognised action — proven in step 5, where it
  --    accumulated 100 attempts rather than being rejected as unknown input.
  RAISE NOTICE 'PASS: brute-force limiter — threshold, lockout, key and action isolation, server-side clamping, fail-closed input';
END
$bruteforce$;

-- 8. Reachability: browser roles must NOT be able to call it. A browser-callable
--    attempt limiter is the account-lockout DoS the lockdown migration removed.
DO $grants$
DECLARE
  v_anon BOOLEAN;
  v_auth BOOLEAN;
  v_service BOOLEAN;
BEGIN
  SELECT has_function_privilege('anon', 'public.consume_auth_attempt_limit(text,text,integer,integer,integer)', 'EXECUTE') INTO v_anon;
  SELECT has_function_privilege('authenticated', 'public.consume_auth_attempt_limit(text,text,integer,integer,integer)', 'EXECUTE') INTO v_auth;
  SELECT has_function_privilege('service_role', 'public.consume_auth_attempt_limit(text,text,integer,integer,integer)', 'EXECUTE') INTO v_service;

  IF v_anon OR v_auth THEN
    RAISE EXCEPTION 'FAIL: consume_auth_attempt_limit must not be reachable from a browser (anon=%, authenticated=%)', v_anon, v_auth;
  END IF;
  IF NOT v_service THEN
    RAISE EXCEPTION 'FAIL: the trusted server-side caller must retain EXECUTE';
  END IF;

  -- The original email-keyed helpers must remain revoked from browser roles.
  IF has_function_privilege('anon', 'public.record_auth_failure(text,text,integer,integer,integer)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.record_auth_failure(text,text,integer,integer,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: the email-keyed record_auth_failure must stay unreachable from a browser';
  END IF;

  RAISE NOTICE 'PASS: brute-force limiter reachability — browser roles denied, service_role retained';
END
$grants$;

ROLLBACK;
