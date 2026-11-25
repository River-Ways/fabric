-- Login/signup brute-force protection (application-owned).
--
-- WHY THIS EXISTS
-- ---------------
-- zzzzzzzzzzzzzz_auth_rate_limit_rpc_lockdown.sql deliberately revoked
-- check_auth_rate_limit / record_auth_failure / reset_auth_rate_limit from
-- anon + authenticated, with the reason stated in that file: they are keyed on
-- a caller-supplied email, so a browser-callable version is an account-lockout
-- denial-of-service — anyone could lock out any account by naming its address.
-- It closed with: "Supabase Auth native throttling is used for browser
-- login/signup/password reset until a trusted server-side, IP-aware rate
-- limiter is implemented."
--
-- MEASURED (2026-10-27, live project kgsgqvatyleetyquffya): 39 consecutive
-- failed password grants returned 400 invalid_credentials and ZERO 429. The
-- platform's default limits throttle verification EMAIL volume, not password
-- attempts, so that interim state left unbounded online password guessing.
-- This migration supplies the missing trusted, IP-aware limiter.
--
-- DESIGN
-- ------
-- * Keyed on a SHA-256 fingerprint of the client IP, computed by the trusted
--   edge function. The raw IP is never stored (privacy) and never appears in
--   audit output. An email is NEVER a key, so this cannot be used to lock a
--   chosen victim out.
-- * Callable only by service_role. It must not be reachable from a browser, or
--   it becomes the very lockout vector the lockdown file removed.
-- * Counts only FAILED attempts, so a legitimate user is never penalised for
--   signing in successfully.
-- * Distinct action namespace ('auth_login'/'auth_signup') from the passkey
--   limiter, so the two never share a counter.
-- * Thresholds are clamped server-side, so a caller cannot widen them.

CREATE OR REPLACE FUNCTION public.consume_auth_attempt_limit(
  p_identifier TEXT,
  p_action TEXT,
  p_max_attempts INTEGER DEFAULT 10,
  p_window_seconds INTEGER DEFAULT 300,
  p_lockout_seconds INTEGER DEFAULT 900
)
RETURNS TABLE(allowed BOOLEAN, attempts INTEGER, retry_after INTEGER)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  r RECORD;
  v_now TIMESTAMPTZ := clock_timestamp();
  v_max INTEGER := LEAST(GREATEST(COALESCE(p_max_attempts, 10), 1), 100);
  v_window INTEGER := LEAST(GREATEST(COALESCE(p_window_seconds, 300), 30), 86400);
  v_lockout INTEGER := LEAST(GREATEST(COALESCE(p_lockout_seconds, 900), 30), 86400);
  v_identifier TEXT := LEFT(TRIM(COALESCE(p_identifier, '')), 255);
  v_action TEXT := LEFT(LOWER(TRIM(COALESCE(p_action, ''))), 100);
BEGIN
  -- Fail closed on invalid input: an unidentifiable caller must never be
  -- treated as unlimited.
  IF v_identifier = '' OR v_action NOT IN ('auth_login', 'auth_signup', 'auth_password_reset') THEN
    RETURN QUERY SELECT FALSE, 0, v_lockout;
    RETURN;
  END IF;

  -- Atomic upsert: the increment and the threshold decision are one statement,
  -- so concurrent requests cannot both observe the same count and over-consume.
  --
  -- Semantics match check_edge_rate_limit (the established convention in this
  -- codebase): the counter is incremented first and the request is refused once
  -- the count EXCEEDS the maximum, so exactly p_max_attempts attempts are
  -- permitted and the next one is refused.
  INSERT INTO public.auth_rate_limits (identifier, action, attempts, last_attempted_at, locked_until)
  VALUES (v_identifier, v_action, 1, v_now, NULL)
  ON CONFLICT (identifier, action) DO UPDATE
    SET attempts = CASE
          -- window elapsed: start a fresh window rather than continuing to accrue
          WHEN public.auth_rate_limits.last_attempted_at < v_now - (v_window || ' seconds')::INTERVAL
            THEN 1
          ELSE public.auth_rate_limits.attempts + 1
        END,
        last_attempted_at = v_now,
        locked_until = CASE
          WHEN public.auth_rate_limits.last_attempted_at < v_now - (v_window || ' seconds')::INTERVAL
            THEN NULL
          WHEN public.auth_rate_limits.attempts + 1 > v_max
            THEN v_now + (v_lockout || ' seconds')::INTERVAL
          ELSE public.auth_rate_limits.locked_until
        END
  RETURNING * INTO r;

  -- Refuse once the allowance is exceeded. The window reset above can never
  -- produce a count above 1, so a fresh window is always allowed.
  IF r.attempts > v_max THEN
    RETURN QUERY SELECT FALSE, r.attempts,
      GREATEST(1, CEIL(EXTRACT(EPOCH FROM (COALESCE(r.locked_until, v_now + (v_lockout || ' seconds')::INTERVAL) - v_now)))::INTEGER);
    RETURN;
  END IF;

  RETURN QUERY SELECT TRUE, r.attempts, 0;
END;
$function$;

-- Reachable only by the trusted server-side caller. The REVOKEs are explicit
-- and repeated here so this file cannot accidentally widen access if it is ever
-- replayed after a blanket grant (998 grants EXECUTE ON ALL FUNCTIONS).
REVOKE ALL ON FUNCTION public.consume_auth_attempt_limit(TEXT, TEXT, INTEGER, INTEGER, INTEGER)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.consume_auth_attempt_limit(TEXT, TEXT, INTEGER, INTEGER, INTEGER)
  TO service_role;

-- Re-assert the pre-auth lockdown. A blanket grant in 998 sorts before this
-- file, but a future migration could re-open it; restating the intent here
-- keeps the browser-facing helpers closed and documents why.
--
-- GUARDED ON EXISTENCE. A bare REVOKE raises 42883 when the function is absent,
-- which aborts the rest of this file — including the PII purge below. These
-- three helpers are defined in zzz_auth_protocol_repair.sql, so a bare REVOKE
-- happens to work in the current chain order, but it makes the file fragile to
-- reordering and silently skips the purge. Each revoke is therefore applied
-- only when the function is actually present.
DO $lockdown$
DECLARE
  v_sig TEXT;
BEGIN
  FOREACH v_sig IN ARRAY ARRAY[
    'public.check_auth_rate_limit(text, text, integer, integer, integer)',
    'public.record_auth_failure(text, text, integer, integer, integer)',
    'public.reset_auth_rate_limit(text, text)'
  ]
  LOOP
    IF to_regprocedure(v_sig) IS NOT NULL THEN
      EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon, authenticated', v_sig);
    END IF;
  END LOOP;
END
$lockdown$;

-- Support the limiter's read path: lookups are always (identifier, action).
CREATE INDEX IF NOT EXISTS idx_auth_rate_limits_lookup
  ON public.auth_rate_limits (identifier, action);

-- ---------------------------------------------------------------------------
-- Data hygiene: the superseded email-keyed helpers stored the SUBMITTED EMAIL
-- as the identifier, so this table holds plaintext addresses from that era.
-- A limiter counter is ephemeral operational state, not a business record, and
-- there is no reason to retain a plaintext address in it. The active limiters
-- key on an irreversible SHA-256 fingerprint, so a non-hashed identifier is
-- either historical residue or a malformed write — both safe to remove.
--
-- Bounded and idempotent: only rows whose identifier is neither a 64-hex
-- fingerprint nor one of the known opaque prefixes are affected.
-- ---------------------------------------------------------------------------
DELETE FROM public.auth_rate_limits
WHERE identifier LIKE '%@%'
  AND identifier !~ '^[0-9a-f]{64}$';
