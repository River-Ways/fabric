-- Regression: the pre-auth limiter is atomic under real concurrency.
--
-- WHY THIS FILE EXISTS
-- The limiter's whole security value is that N simultaneous requests cannot
-- each observe the same pre-increment count and all be allowed. A sequential
-- test cannot detect that: it passes against a non-atomic implementation too.
-- The report previously quoted concurrency numbers that were produced ad hoc,
-- which is not reproducible evidence. This suite makes them reproducible.
--
-- The mechanism is the one the implementation actually relies on:
--   INSERT ... ON CONFLICT (identifier, action) DO UPDATE ... RETURNING *
-- which takes a row lock and re-evaluates, so the increments serialize. If
-- that is ever replaced with a read-then-write, the over-consumption this file
-- looks for reappears, and this suite fails.
--
-- Run in the disposable database created by scripts/verify-local-ci.sh, after
-- the full migration chain has been applied. Requires the dblink extension,
-- which is present in the postgres:15 image (postgresql-contrib).

BEGIN;

CREATE EXTENSION IF NOT EXISTS dblink;

DO $concurrency$
DECLARE
  v_key       TEXT;
  v_allowed   INT;
  v_recorded  INT;
  v_conn      TEXT;
  i           INT;
  v_n         INT := 40;   -- concurrent callers
  v_max       INT := 10;   -- permitted attempts
  v_rejected  INT;
BEGIN
  -- Fail loudly rather than skipping: a silently-skipped concurrency test is
  -- how an atomicity regression ships unnoticed.
  IF NOT EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'dblink') THEN
    RAISE EXCEPTION 'FAIL: dblink unavailable — the concurrency proof cannot run, so it must not report success';
  END IF;

  v_key := 'auth-ip-v1:' || encode(gen_random_bytes(16), 'hex');

  -- Open v_n independent connections so the calls genuinely overlap rather
  -- than being serialised inside one session.
  FOR i IN 1..v_n LOOP
    v_conn := 'conc_' || i;
    PERFORM dblink_connect(v_conn, 'dbname=' || current_database());
  END LOOP;

  -- Dispatch all v_n calls before collecting any result. This is what creates
  -- the race: every backend runs the upsert while the others are in flight.
  FOR i IN 1..v_n LOOP
    PERFORM dblink_send_query(
      'conc_' || i,
      format(
        'SELECT allowed FROM public.consume_auth_attempt_limit(%L, %L, %s, 300, 900)',
        v_key, 'auth_login', v_max
      )
    );
  END LOOP;

  -- Collect. dblink_get_result blocks until each backend returns.
  v_allowed := 0;
  FOR i IN 1..v_n LOOP
    SELECT count(*) FILTER (WHERE t.allowed) INTO v_rejected
    FROM dblink_get_result('conc_' || i) AS t(allowed boolean);
    v_allowed := v_allowed + COALESCE(v_rejected, 0);
  END LOOP;

  FOR i IN 1..v_n LOOP
    PERFORM dblink_disconnect('conc_' || i);
  END LOOP;

  SELECT attempts INTO v_recorded
  FROM public.auth_rate_limits
  WHERE identifier = v_key AND action = 'auth_login';

  -- 1. Exactly v_max concurrent callers are permitted. Not v_max-1 (which would
  --    mean lost updates) and not more (which would mean over-consumption).
  IF v_allowed <> v_max THEN
    RAISE EXCEPTION
      'FAIL: % concurrent callers with max=% must allow exactly %, got %',
      v_n, v_max, v_max, v_allowed;
  END IF;

  -- 2. Every call must be counted. If some increments were lost, the stored
  --    count would be below v_n and the limit would be trivially bypassable by
  --    racing.
  IF v_recorded <> v_n THEN
    RAISE EXCEPTION
      'FAIL: % concurrent calls must record exactly % attempts, got % (lost updates)',
      v_n, v_n, v_recorded;
  END IF;

  RAISE NOTICE
    'PASS: concurrency — % simultaneous callers, exactly % allowed, all % attempts recorded',
    v_n, v_max, v_n;
END
$concurrency$;

-- A second shape: a burst well above the limit must still admit only the
-- limit, and the excess must be refused rather than merely counted.
--
-- The concurrency level is bounded by the server's connection budget, because
-- each simulated caller holds a real backend. postgres:15 defaults to
-- max_connections = 100 with 3 reserved for superusers, so 60 leaves headroom
-- for the harness session. Asserting a number the server cannot support would
-- fail for a reason that has nothing to do with atomicity.
DO $burst$
DECLARE
  v_key      TEXT;
  v_allowed  INT;
  v_conn     TEXT;
  i          INT;
  v_n        INT := 60;
  v_max      INT := 5;
  v_partial  INT;
  v_budget   INT;
BEGIN
  SELECT setting::int - 5 INTO v_budget FROM pg_settings WHERE name = 'max_connections';
  IF v_n > v_budget THEN
    RAISE EXCEPTION
      'FAIL: burst level % exceeds the connection budget %; lower it rather than skipping the proof',
      v_n, v_budget;
  END IF;
  v_key := 'auth-ip-v1:' || encode(gen_random_bytes(16), 'hex');

  FOR i IN 1..v_n LOOP
    PERFORM dblink_connect('burst_' || i, 'dbname=' || current_database());
  END LOOP;
  FOR i IN 1..v_n LOOP
    PERFORM dblink_send_query(
      'burst_' || i,
      format(
        'SELECT allowed FROM public.consume_auth_attempt_limit(%L, %L, %s, 300, 900)',
        v_key, 'auth_signup', v_max
      )
    );
  END LOOP;

  v_allowed := 0;
  FOR i IN 1..v_n LOOP
    SELECT count(*) FILTER (WHERE t.allowed) INTO v_partial
    FROM dblink_get_result('burst_' || i) AS t(allowed boolean);
    v_allowed := v_allowed + COALESCE(v_partial, 0);
  END LOOP;
  FOR i IN 1..v_n LOOP
    PERFORM dblink_disconnect('burst_' || i);
  END LOOP;

  IF v_allowed <> v_max THEN
    RAISE EXCEPTION 'FAIL: burst of % with max=% must allow exactly %, got %',
      v_n, v_max, v_max, v_allowed;
  END IF;

  RAISE NOTICE 'PASS: burst — % simultaneous callers with max=% admitted exactly %', v_n, v_max, v_max;
END
$burst$;

-- Independent keys must not contend: one caller exhausting its allowance must
-- not consume another's. This is the tenant-isolation property expressed at
-- the limiter level.
DO $isolation$
DECLARE
  v_a    TEXT := 'auth-ip-v1:' || encode(gen_random_bytes(16), 'hex');
  v_b    TEXT := 'auth-ip-v1:' || encode(gen_random_bytes(16), 'hex');
  r      RECORD;
  i      INT;
BEGIN
  FOR i IN 1..3 LOOP
    PERFORM * FROM public.consume_auth_attempt_limit(v_a, 'auth_login', 3, 300, 900);
  END LOOP;
  -- A is now exhausted.
  SELECT * INTO r FROM public.consume_auth_attempt_limit(v_a, 'auth_login', 3, 300, 900);
  IF r.allowed THEN
    RAISE EXCEPTION 'FAIL: key A should be exhausted after 3 attempts';
  END IF;
  -- B must be untouched.
  SELECT * INTO r FROM public.consume_auth_attempt_limit(v_b, 'auth_login', 3, 300, 900);
  IF NOT r.allowed THEN
    RAISE EXCEPTION 'FAIL: key B must be unaffected by key A exhaustion, got allowed=% attempts=%',
      r.allowed, r.attempts;
  END IF;
  IF r.attempts <> 1 THEN
    RAISE EXCEPTION 'FAIL: key B must start its own count at 1, got %', r.attempts;
  END IF;
  RAISE NOTICE 'PASS: key isolation — one key exhausting its allowance does not consume another''s';
END
$isolation$;

ROLLBACK;
