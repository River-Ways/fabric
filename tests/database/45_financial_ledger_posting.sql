-- ============================================================================
-- AVZ-26 ACHIEVEMENT 2 — PERMANENT FINANCIAL LEDGER REGRESSION SUITE
-- ============================================================================
-- Exercises the REAL invoice -> journal posting path against a real database.
-- It does not assert grants or function existence: it performs postings and
-- reads the resulting ledger rows, which is the only way to detect the defect
-- class this suite was created for. Every one of the following was invisible
-- to the migration chain and to the pre-existing suites, because plpgsql
-- resolves record fields and function return shapes at EXECUTION time:
--
--   avenize_post_invoice_to_ledger   v_staff_id := get_current_staff()
--                                    -> get_current_staff returns a TABLE
--   avenize_post_journal_entry       (select user_id from get_current_staff())
--                                    -> no user_id column
--   avenize_post_journal_entry       entry_number never populated (NOT NULL)
--   avenize_post_invoice_to_ledger   v_invoice.issued_at (column absent)
--   create_journal_entry_with_lines  posted_by = auth.uid() (FK -> staff(id))
--
-- Coverage: the 10 required behaviours plus a negative control for each of the
-- five named failure modes. A negative control is a deliberately wrong action
-- that MUST fail; if it succeeds the control is vacuous and the suite aborts.
--
-- Run against a database with the full migration chain applied:
--   psql -v ON_ERROR_STOP=1 -f tests/database/45_financial_ledger_posting.sql
--
-- Self-isolating: it creates its own fixtures under a unique run prefix and
-- removes them at the end, so a re-run cannot be satisfied by residue from a
-- previous run (a stale fixture makes a broken path look healthy).
-- ============================================================================

\set ON_ERROR_STOP on

-- No wrapping transaction. Two reasons:
--   * the concurrency test uses dblink, which is a SEPARATE session and cannot
--     see fixtures that are still uncommitted in this one;
--   * each posting must be its own transaction so the rollback control is
--     meaningful (a single enclosing transaction would make it vacuous).
-- Isolation is therefore explicit: unique per-run ids, plus a start-of-run and
-- end-of-run sweep of anything tagged AVZ26.
CREATE SCHEMA IF NOT EXISTS tests;
SET search_path = tests, public;

-- Durable record of what the concurrency test actually observed, so the
-- evidence outlives the fixture teardown.
CREATE TABLE IF NOT EXISTS tests.ledger_evidence (
  metric text PRIMARY KEY,
  value bigint NOT NULL,
  detail text,
  recorded_at timestamptz NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

-- Assert a boolean; abort the suite when it is not true.
CREATE OR REPLACE FUNCTION tests.led_assert(p_condition boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_condition IS NOT TRUE THEN
    RAISE EXCEPTION 'LEDGER SUITE FAIL: %', p_description;
  END IF;
END $$;

-- Assert that p_sql raises. Proves a negative control actually fires.
CREATE OR REPLACE FUNCTION tests.led_assert_raises(p_sql text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_sql;
  EXCEPTION WHEN others THEN
    RETURN;                        -- expected
  END;
  RAISE EXCEPTION 'LEDGER SUITE FAIL (vacuous control): % did not raise', p_description;
END $$;

-- ---------------------------------------------------------------------------
-- Fixtures
-- ---------------------------------------------------------------------------
-- Sweep anything a previously aborted run may have left behind, so no
-- assertion can be satisfied by residue from an earlier execution.
DELETE FROM public.journal_lines  WHERE business_id IN (SELECT id FROM public.businesses WHERE name LIKE 'AVZ26 Biz %');
DELETE FROM public.journal_entries WHERE business_id IN (SELECT id FROM public.businesses WHERE name LIKE 'AVZ26 Biz %');
DELETE FROM public.invoices        WHERE business_id IN (SELECT id FROM public.businesses WHERE name LIKE 'AVZ26 Biz %');
DELETE FROM public.accounts        WHERE business_id IN (SELECT id FROM public.businesses WHERE name LIKE 'AVZ26 Biz %');
DELETE FROM public.staff           WHERE email LIKE 'avz26-%@example.com';
DELETE FROM public.businesses      WHERE name LIKE 'AVZ26 Biz %';
DELETE FROM public.organizations   WHERE name LIKE 'AVZ26 Ledger Org %';
DELETE FROM auth.users             WHERE email LIKE 'avz26-%@example.com';

-- Unique per run so a previous run's rows can never satisfy an assertion.
CREATE TABLE IF NOT EXISTS tests.led_ctx (
  org_id uuid, biz_a uuid, biz_b uuid, user_a uuid, user_b uuid,
  staff_a uuid, staff_b uuid, inv_a uuid, inv_b uuid, tag text
);
DELETE FROM tests.led_ctx;
INSERT INTO tests.led_ctx
SELECT
  gen_random_uuid() AS org_id,
  gen_random_uuid() AS biz_a,
  gen_random_uuid() AS biz_b,
  gen_random_uuid() AS user_a,
  gen_random_uuid() AS user_b,
  gen_random_uuid() AS staff_a,
  gen_random_uuid() AS staff_b,
  gen_random_uuid() AS inv_a,
  gen_random_uuid() AS inv_b,
  'avz26-' || substr(gen_random_uuid()::text, 1, 8) AS tag;

INSERT INTO organizations (id, name)
SELECT org_id, 'AVZ26 Ledger Org ' || tag FROM led_ctx;

INSERT INTO businesses (id, name, organization_id, base_currency, entity_type)
SELECT biz_a, 'AVZ26 Biz A ' || tag, org_id, 'NGN', 'company' FROM led_ctx
UNION ALL
SELECT biz_b, 'AVZ26 Biz B ' || tag, org_id, 'NGN', 'company' FROM led_ctx;

INSERT INTO auth.users (id, email)
SELECT user_a, 'avz26-a-' || tag || '@example.com' FROM led_ctx
UNION ALL
SELECT user_b, 'avz26-b-' || tag || '@example.com' FROM led_ctx;

INSERT INTO staff (id, business_id, user_id, name, email, role, member_kind, active)
SELECT staff_a, biz_a, user_a, 'AVZ26 Owner A', 'avz26-a-' || tag || '@example.com', 'owner', 'owner', true FROM led_ctx
UNION ALL
SELECT staff_b, biz_b, user_b, 'AVZ26 Owner B', 'avz26-b-' || tag || '@example.com', 'owner', 'owner', true FROM led_ctx;

-- Default chart of accounts for business A (the suite's main tenant).
SELECT set_config('request.jwt.claims',
  json_build_object('sub', (SELECT user_a::text FROM led_ctx), 'role', 'authenticated')::text, false);
SELECT public.ensure_business_default_accounts((SELECT biz_a FROM led_ctx), 'NGN');

-- Business B gets accounts too, so cross-tenant controls can prove the guard
-- is about business membership and not merely a missing chart of accounts.
SELECT set_config('request.jwt.claims',
  json_build_object('sub', (SELECT user_b::text FROM led_ctx), 'role', 'authenticated')::text, false);
SELECT public.ensure_business_default_accounts((SELECT biz_b FROM led_ctx), 'NGN');

-- Invoices: one per tenant.
INSERT INTO invoices (id, business_id, client_name, subtotal, total, currency, issue_date, status)
SELECT inv_a, biz_a, 'AVZ26 Client A', 100000, 100000, 'NGN', current_date, 'sent' FROM led_ctx;

INSERT INTO invoices (id, business_id, client_name, subtotal, total, currency, issue_date, status)
SELECT inv_b, biz_b, 'AVZ26 Client B', 50000, 50000, 'NGN', current_date, 'sent' FROM led_ctx;

-- ---------------------------------------------------------------------------
-- 1. Invoice posting creates the correct journal entry
-- ---------------------------------------------------------------------------
SELECT set_config('request.jwt.claims',
  json_build_object('sub', (SELECT user_a::text FROM led_ctx), 'role', 'authenticated')::text, false);

SELECT tests.led_assert(
  public.avenize_post_invoice_to_ledger(
    (SELECT biz_a FROM led_ctx),
    (SELECT inv_a FROM led_ctx),
    (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM led_ctx) AND code = '1100'),
    (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM led_ctx) AND code = '4000')
  ) IS NOT NULL,
  '1. invoice posting returns a journal id');

SELECT tests.led_assert(
  (SELECT count(*) FROM journal_entries je
    WHERE je.business_id = (SELECT biz_a FROM led_ctx)
      AND je.source_type = 'invoice'
      AND je.source_id = (SELECT inv_a FROM led_ctx)) = 1,
  '1. exactly one journal entry exists for the invoice');

SELECT tests.led_assert(
  (SELECT count(*) FROM journal_lines jl
    WHERE jl.journal_entry_id = (
      SELECT je.id FROM journal_entries je
      WHERE je.business_id = (SELECT biz_a FROM led_ctx) AND je.source_id = (SELECT inv_a FROM led_ctx))) = 2,
  '1. the journal entry has the two expected lines (AR / Revenue)');

-- ---------------------------------------------------------------------------
-- 2. Debits equal credits
-- ---------------------------------------------------------------------------
SELECT tests.led_assert(
  (SELECT round(sum(jl.debit),2) = round(sum(jl.credit),2)
     AND sum(jl.debit) > 0
   FROM journal_lines jl
   WHERE jl.journal_entry_id = (
     SELECT je.id FROM journal_entries je
     WHERE je.business_id = (SELECT biz_a FROM led_ctx) AND je.source_id = (SELECT inv_a FROM led_ctx))),
  '2. the posted journal entry is balanced');

SELECT tests.led_assert(
  (SELECT sum(jl.debit) FROM journal_lines jl
    WHERE jl.journal_entry_id = (
      SELECT je.id FROM journal_entries je
      WHERE je.business_id = (SELECT biz_a FROM led_ctx) AND je.source_id = (SELECT inv_a FROM led_ctx))) = 100000,
  '2. the receivable debit equals the invoice total');

-- ---------------------------------------------------------------------------
-- 3. Staff attribution resolves to the correct staff UUID
-- ---------------------------------------------------------------------------
SELECT tests.led_assert(
  (SELECT je.posted_by FROM journal_entries je
    WHERE je.business_id = (SELECT biz_a FROM led_ctx) AND je.source_id = (SELECT inv_a FROM led_ctx))
    = (SELECT staff_a FROM led_ctx),
  '3. posted_by is the caller''s staff row id (not the auth user id)');

SELECT tests.led_assert(
  (SELECT je.posted_by FROM journal_entries je
    WHERE je.business_id = (SELECT biz_a FROM led_ctx) AND je.source_id = (SELECT inv_a FROM led_ctx))
    <> (SELECT user_a FROM led_ctx),
  '3. posted_by is NOT the auth.users id (the FK defect)');

-- ---------------------------------------------------------------------------
-- 4. Business attribution is correct
-- ---------------------------------------------------------------------------
SELECT tests.led_assert(
  (SELECT bool_and(jl.business_id = (SELECT biz_a FROM led_ctx))
   FROM journal_lines jl
   WHERE jl.journal_entry_id = (
     SELECT je.id FROM journal_entries je
     WHERE je.business_id = (SELECT biz_a FROM led_ctx) AND je.source_id = (SELECT inv_a FROM led_ctx))),
  '4. every journal line carries the posting business');

SELECT tests.led_assert(
  NOT EXISTS (SELECT 1 FROM journal_entries WHERE business_id = (SELECT biz_b FROM led_ctx)),
  '4. no journal row was written to the other tenant');

-- ---------------------------------------------------------------------------
-- 5. Cross-business posting is rejected  (NEGATIVE CONTROL)
-- ---------------------------------------------------------------------------
-- Tenant A authenticated, but posting tenant B's invoice. Must not succeed.
SELECT tests.led_assert_raises(
  format('SELECT public.avenize_post_invoice_to_ledger(%L, %L, %L, %L)',
    (SELECT biz_b FROM led_ctx), (SELECT inv_b FROM led_ctx),
    (SELECT id FROM accounts WHERE business_id = (SELECT biz_b FROM led_ctx) AND code = '1100'),
    (SELECT id FROM accounts WHERE business_id = (SELECT biz_b FROM led_ctx) AND code = '4000')),
  '5. cross-business invoice posting');

-- An account belonging to the other tenant must be refused even for an
-- in-tenant invoice: the guard is per-account, not just per-invoice.
SELECT tests.led_assert_raises(
  format('SELECT public.avenize_post_invoice_to_ledger(%L, %L, %L, %L)',
    (SELECT biz_a FROM led_ctx), (SELECT inv_a FROM led_ctx),
    (SELECT id FROM accounts WHERE business_id = (SELECT biz_b FROM led_ctx) AND code = '1100'),
    (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM led_ctx) AND code = '4000')),
  '5. foreign-tenant account on an in-tenant invoice');

SELECT tests.led_assert(
  NOT EXISTS (SELECT 1 FROM journal_entries
              WHERE business_id = (SELECT biz_b FROM led_ctx) AND source_id = (SELECT inv_b FROM led_ctx)),
  '5. the rejected cross-tenant posting wrote nothing');

-- ---------------------------------------------------------------------------
-- 6. Duplicate posting does not create duplicate journals
-- ---------------------------------------------------------------------------
SELECT public.avenize_post_invoice_to_ledger(
  (SELECT biz_a FROM led_ctx),
  (SELECT inv_a FROM led_ctx),
  (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM led_ctx) AND code = '1100'),
  (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM led_ctx) AND code = '4000')
);

SELECT tests.led_assert(
  (SELECT count(*) FROM journal_entries
    WHERE business_id = (SELECT biz_a FROM led_ctx) AND source_id = (SELECT inv_a FROM led_ctx)) = 1,
  '6. a repeated posting is idempotent (still exactly one journal entry)');

SELECT tests.led_assert(
  (SELECT count(*) FROM journal_lines jl
    WHERE jl.journal_entry_id = (
      SELECT je.id FROM journal_entries je
      WHERE je.business_id = (SELECT biz_a FROM led_ctx) AND je.source_id = (SELECT inv_a FROM led_ctx))) = 2,
  '6. the repeated posting did not append duplicate lines');

-- NEGATIVE CONTROL: an unbalanced journal must be refused, so a "duplicate"
-- cannot be produced by a second, differently-shaped posting.
SELECT tests.led_assert_raises(
  format($q$SELECT public.avenize_post_journal_entry(%L, current_date, 'unbalanced', %s, 'unbalanced-ref', 'manual', null, 'NGN', 'unbalanced-key')$q$,
    (SELECT biz_a FROM led_ctx),
    $$'[{"account_id":"$$ || (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM led_ctx) AND code='1100') || $$","debit":500,"credit":0},{"account_id":"$$ || (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM led_ctx) AND code='4000') || $$","debit":0,"credit":400}]'$$),
  '6. unbalanced journal');

-- ---------------------------------------------------------------------------
-- 7 & 10. Concurrent postings succeed with unique journal numbers
-- ---------------------------------------------------------------------------
-- Driven through dblink so each posting runs in its OWN session and its own
-- transaction: that is the only way to exercise real concurrency. A DO block
-- with PERFORM calls would run them serially in one transaction and prove
-- nothing about numbering under contention.
DO $$
DECLARE
  v_conn text;
  v_conn_ok text;
  v_ok boolean := false;
  v_candidates text[];
  v_n int := 8;              -- >= 8 concurrent postings (AVZ-26 requirement)
  v_biz uuid; v_staff uuid; v_user uuid;
  v_ar uuid; v_rev uuid;
  v_sql text;
  v_id uuid;
  v_lines text;
  v_ref text;
  v_dummy text;
  v_drained bigint;
  v_nums text[];
  v_distinct int;
BEGIN
  SELECT biz_a, staff_a, user_a INTO v_biz, v_staff, v_user FROM led_ctx;
  SELECT id INTO v_ar FROM accounts WHERE business_id = v_biz AND code = '1100';
  SELECT id INTO v_rev FROM accounts WHERE business_id = v_biz AND code = '4000';

  BEGIN
    CREATE EXTENSION IF NOT EXISTS dblink;
  EXCEPTION WHEN others THEN
    RAISE EXCEPTION 'LEDGER SUITE FAIL: dblink unavailable, concurrency cannot be proven';
  END;

  -- Local Docker uses POSTGRES_PASSWORD=test; CI uses postgres. Try both, then
  -- trust/peer. The first candidate that connects wins.
  v_candidates := ARRAY[
    format('dbname=%s user=%s host=127.0.0.1 port=%s password=test', current_database(), current_user, current_setting('port')),
    format('dbname=%s user=%s host=127.0.0.1 port=%s password=postgres', current_database(), current_user, current_setting('port')),
    format('dbname=%s user=%s host=127.0.0.1 port=%s', current_database(), current_user, current_setting('port'))
  ];
  FOREACH v_conn IN ARRAY v_candidates LOOP
    BEGIN
      PERFORM dblink_connect('avz26_conc', v_conn);
      v_ok := true;
      v_conn_ok := v_conn;
      EXIT;
    EXCEPTION WHEN others THEN
      BEGIN
        PERFORM dblink_disconnect('avz26_conc');
      EXCEPTION WHEN others THEN
        NULL;
      END;
    END;
  END LOOP;
  IF NOT v_ok THEN
    RAISE EXCEPTION 'LEDGER SUITE FAIL: could not open a second session for the concurrency test';
  END IF;

  -- The session must act as the owner. Set the JWT claims GUC on the dblink
  -- session once, as a separate statement: dblink_exec runs it to completion
  -- on the persistent connection, so the claim is in place before any posting
  -- query. (A single multi-statement dblink() string would concatenate every
  -- result set, and a FROM-subquery ordering is not guaranteed.)
  -- dblink_exec refuses a statement that returns rows, and set_config always
  -- returns one, so execute it through dblink() and discard the value. The GUC
  -- is session-scoped (is_local = false), so it persists for later queries on
  -- this connection.
  SELECT x INTO v_dummy FROM dblink('avz26_conc', format(
    $q$SELECT set_config('request.jwt.claims', %L, false)$q$,
    json_build_object('sub', v_user::text, 'role', 'authenticated')::text)) AS t(x text);

  -- Open v_n SEPARATE named connections and dispatch every posting with
  -- dblink_send_query BEFORE collecting any result. dblink() is synchronous:
  -- a loop of dblink() calls runs the postings one after another and proves
  -- nothing about numbering under contention. dblink_send_query is
  -- asynchronous, so all v_n statements are in flight at once and the server
  -- executes them concurrently.
  FOR i IN 1..v_n LOOP
    v_lines := format(
      $f$'[{"account_id":"%s","debit":%s,"credit":0},{"account_id":"%s","debit":0,"credit":%s}]'$f$,
      v_ar, 100 + i, v_rev, 100 + i);
    v_ref := 'conc-key-' || i;
    v_sql := format(
      $q$SELECT public.avenize_post_journal_entry(
           %L::uuid, current_date, %L, %s::jsonb, %L, 'manual', null, 'NGN', %L)$q$,
      v_biz::text,
      'concurrent entry ' || i,
      v_lines,
      v_ref,
      v_ref
    );
    PERFORM dblink_connect('avz26_conc_' || i, v_conn_ok);
    -- Carry the same JWT claims into this connection. dblink_exec refuses a
    -- statement that returns rows and set_config always returns one, so run it
    -- through dblink() and discard the value (the GUC is session-scoped).
    SELECT x INTO v_dummy FROM dblink('avz26_conc_' || i, format(
      $q$SELECT set_config('request.jwt.claims', %L, false)$q$,
      json_build_object('sub', v_user::text, 'role', 'authenticated')::text)) AS t(x text);
    PERFORM dblink_send_query('avz26_conc_' || i, v_sql);
  END LOOP;

  -- Collect the results only after every statement is already running.
  FOR i IN 1..v_n LOOP
    SELECT r INTO v_id FROM dblink_get_result('avz26_conc_' || i) AS t(r uuid);
    IF v_id IS NULL THEN
      RAISE EXCEPTION 'LEDGER SUITE FAIL: concurrent posting % returned no journal id', i;
    END IF;
    -- Drain the (empty) trailing result set so the connection returns to idle.
    SELECT count(*) INTO v_drained FROM dblink_get_result('avz26_conc_' || i) AS t(r uuid);
    PERFORM dblink_disconnect('avz26_conc_' || i);
  END LOOP;

  PERFORM dblink_disconnect('avz26_conc');

  -- 7. all postings landed
  SELECT count(*) INTO v_n FROM journal_entries
   WHERE business_id = v_biz AND source_type = 'manual' AND reference LIKE 'conc-key-%';
  IF v_n <> 8 THEN
    RAISE EXCEPTION 'LEDGER SUITE FAIL: 7. expected 8 concurrent journals, found %', v_n;
  END IF;

  -- 10. journal numbers are unique
  SELECT array_agg(entry_number), count(DISTINCT entry_number)
    INTO v_nums, v_distinct
  FROM journal_entries
  WHERE business_id = v_biz AND source_type = 'manual' AND reference LIKE 'conc-key-%';
  IF v_distinct <> 8 THEN
    RAISE EXCEPTION 'LEDGER SUITE FAIL: 10. concurrent postings produced % distinct entry numbers, expected 8', v_distinct;
  END IF;

  -- 10. and every number is populated (the NOT NULL defect)
  IF EXISTS (SELECT 1 FROM unnest(v_nums) x WHERE x IS NULL OR btrim(x) = '') THEN
    RAISE EXCEPTION 'LEDGER SUITE FAIL: 10. an entry number was empty';
  END IF;

  -- Record the concurrency result durably. The suite tears its fixtures down,
  -- so without this the evidence would vanish with them and only the pass/fail
  -- notice would remain. 46_financial_ledger_concurrency_evidence.sql reads it.
  INSERT INTO tests.ledger_evidence(metric, value, detail)
  VALUES ('concurrent_postings', v_n, 'sessions posting simultaneously'),
         ('distinct_entry_numbers', v_distinct, 'unique journal numbers observed')
  ON CONFLICT (metric) DO UPDATE SET value = excluded.value, detail = excluded.detail,
                                     recorded_at = now();
END $$;

-- ---------------------------------------------------------------------------
-- 8. Failed posting rolls back cleanly  (NEGATIVE CONTROL)
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_biz uuid; v_before_entries int; v_before_lines int;
  v_after_entries int; v_after_lines int;
BEGIN
  SELECT biz_a INTO v_biz FROM led_ctx;
  SELECT count(*) INTO v_before_entries FROM journal_entries WHERE business_id = v_biz;
  SELECT count(*) INTO v_before_lines FROM journal_lines WHERE business_id = v_biz;

  -- A two-line journal whose second line names a non-existent account. The
  -- whole statement must abort; no partial journal may survive.
  BEGIN
    PERFORM public.avenize_post_journal_entry(
      v_biz, current_date, 'rollback probe',
      jsonb_build_array(
        jsonb_build_object('account_id', (SELECT id FROM accounts WHERE business_id = v_biz AND code='1100'), 'debit', 100, 'credit', 0),
        jsonb_build_object('account_id', '00000000-0000-0000-0000-000000000000'::uuid, 'debit', 0, 'credit', 100)
      ),
      'rollback-ref', 'manual', null, 'NGN', 'rollback-key'
    );
    RAISE EXCEPTION 'LEDGER SUITE FAIL (vacuous control): 8. a posting with a foreign account succeeded';
  EXCEPTION
    WHEN raise_exception THEN
      -- Re-raise only our own vacuity signal; any other error is the expected
      -- rejection from the posting function.
      IF SQLERRM LIKE 'LEDGER SUITE FAIL%' THEN RAISE; END IF;
  END;

  SELECT count(*) INTO v_after_entries FROM journal_entries WHERE business_id = v_biz;
  SELECT count(*) INTO v_after_lines FROM journal_lines WHERE business_id = v_biz;
  IF v_after_entries <> v_before_entries OR v_after_lines <> v_before_lines THEN
    RAISE EXCEPTION 'LEDGER SUITE FAIL: 8. a failed posting left residue (entries % -> %, lines % -> %)',
      v_before_entries, v_after_entries, v_before_lines, v_after_lines;
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 9. Missing staff identity fails closed
-- ---------------------------------------------------------------------------
-- A genuine auth user with no staff row in the target business.
DO $$
DECLARE
  v_biz uuid; v_ar uuid; v_rev uuid; v_orphan uuid := gen_random_uuid();
BEGIN
  SELECT biz_a INTO v_biz FROM led_ctx;
  SELECT id INTO v_ar FROM accounts WHERE business_id = v_biz AND code='1100';
  SELECT id INTO v_rev FROM accounts WHERE business_id = v_biz AND code='4000';

  INSERT INTO auth.users (id, email) VALUES (v_orphan, 'avz26-orphan-' || v_orphan::text || '@example.com');

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_orphan::text, 'role', 'authenticated')::text, false);

  -- Must raise, not post anonymously.
  BEGIN
    PERFORM public.avenize_post_journal_entry(
      v_biz, current_date, 'orphan probe',
      jsonb_build_array(
        jsonb_build_object('account_id', v_ar, 'debit', 10, 'credit', 0),
        jsonb_build_object('account_id', v_rev, 'debit', 0, 'credit', 10)
      ),
      'orphan-ref', 'manual', null, 'NGN', 'orphan-key'
    );
    RAISE EXCEPTION 'LEDGER SUITE FAIL (vacuous control): 9. a caller with no staff row was allowed to post';
  EXCEPTION
    WHEN raise_exception THEN
      IF SQLERRM LIKE 'LEDGER SUITE FAIL%' THEN RAISE; END IF;
  END;

  -- Same for the manual UI path.
  BEGIN
    PERFORM public.create_journal_entry_with_lines(
      v_biz, current_date, 'orphan-ref', 'orphan probe', 'NGN',
      jsonb_build_array(
        jsonb_build_object('account_id', v_ar, 'debit', 10, 'credit', 0),
        jsonb_build_object('account_id', v_rev, 'debit', 0, 'credit', 10)
      )
    );
    RAISE EXCEPTION 'LEDGER SUITE FAIL (vacuous control): 9. manual posting allowed a caller with no staff row';
  EXCEPTION
    WHEN raise_exception THEN
      IF SQLERRM LIKE 'LEDGER SUITE FAIL%' THEN RAISE; END IF;
  END;

  IF EXISTS (SELECT 1 FROM journal_entries WHERE reference = 'orphan-ref') THEN
    RAISE EXCEPTION 'LEDGER SUITE FAIL: 9. the unauthenticated attempt wrote a journal row';
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 10b. Journal numbering under concurrency — uniqueness across the tenant
-- ---------------------------------------------------------------------------
SELECT tests.led_assert(
  (SELECT count(*) = count(DISTINCT entry_number)
   FROM journal_entries WHERE business_id = (SELECT biz_a FROM led_ctx)),
  '10. every journal entry number in the tenant is unique');

SELECT tests.led_assert(
  NOT EXISTS (SELECT 1 FROM journal_entries
              WHERE business_id = (SELECT biz_a FROM led_ctx)
                AND (entry_number IS NULL OR btrim(entry_number) = '')),
  '10. no journal entry has an empty number');

-- ---------------------------------------------------------------------------
-- The manual UI path (Accounting.tsx -> create_journal_entry_with_lines)
-- ---------------------------------------------------------------------------
SELECT set_config('request.jwt.claims',
  json_build_object('sub', (SELECT user_a::text FROM led_ctx), 'role', 'authenticated')::text, false);

SELECT tests.led_assert(
  public.create_journal_entry_with_lines(
    (SELECT biz_a FROM led_ctx), current_date, 'ui-ref', 'manual entry', 'NGN',
    jsonb_build_array(
      jsonb_build_object('account_id', (SELECT id FROM accounts WHERE business_id=(SELECT biz_a FROM led_ctx) AND code='1100'), 'debit', 250, 'credit', 0),
      jsonb_build_object('account_id', (SELECT id FROM accounts WHERE business_id=(SELECT biz_a FROM led_ctx) AND code='4000'), 'debit', 0, 'credit', 250)
    )
  ) IS NOT NULL,
  'manual path: create_journal_entry_with_lines returns a journal id');

SELECT tests.led_assert(
  (SELECT je.posted_by FROM journal_entries je
    WHERE je.business_id = (SELECT biz_a FROM led_ctx) AND je.reference = 'ui-ref')
    = (SELECT staff_a FROM led_ctx),
  'manual path: posted_by is the staff row id');

-- NEGATIVE CONTROL: the manual path must also refuse an unbalanced entry.
SELECT tests.led_assert_raises(
  format($q$SELECT public.create_journal_entry_with_lines(%L, current_date, 'ui-bad', 'bad', 'NGN', %s)$q$,
    (SELECT biz_a FROM led_ctx),
    format($f$'[{"account_id":"%s","debit":900,"credit":0},{"account_id":"%s","debit":0,"credit":100}]'$f$,
      (SELECT id FROM accounts WHERE business_id=(SELECT biz_a FROM led_ctx) AND code='1100'),
      (SELECT id FROM accounts WHERE business_id=(SELECT biz_a FROM led_ctx) AND code='4000'))),
  'manual path: unbalanced journal');

-- ---------------------------------------------------------------------------
-- Teardown — remove this run's fixtures so a re-run cannot be satisfied by
-- residue (the failure mode that made an earlier draft of this suite vacuous).
-- ---------------------------------------------------------------------------
SELECT set_config('request.jwt.claims', '', false);

DELETE FROM journal_lines WHERE business_id IN (SELECT biz_a FROM led_ctx UNION ALL SELECT biz_b FROM led_ctx);
DELETE FROM journal_entries WHERE business_id IN (SELECT biz_a FROM led_ctx UNION ALL SELECT biz_b FROM led_ctx);
DELETE FROM invoices WHERE business_id IN (SELECT biz_a FROM led_ctx UNION ALL SELECT biz_b FROM led_ctx);
DELETE FROM accounts WHERE business_id IN (SELECT biz_a FROM led_ctx UNION ALL SELECT biz_b FROM led_ctx);
DELETE FROM staff WHERE id IN (SELECT staff_a FROM led_ctx UNION ALL SELECT staff_b FROM led_ctx);
DELETE FROM businesses WHERE id IN (SELECT biz_a FROM led_ctx UNION ALL SELECT biz_b FROM led_ctx);
DELETE FROM organizations WHERE id IN (SELECT org_id FROM led_ctx);
DELETE FROM auth.users WHERE id IN (SELECT user_a FROM led_ctx UNION ALL SELECT user_b FROM led_ctx);

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM businesses b WHERE b.name LIKE 'AVZ26 Biz %')
     OR EXISTS (SELECT 1 FROM journal_entries je WHERE je.reference LIKE 'conc-key-%'
                                                  OR je.reference IN ('rollback-ref','orphan-ref','ui-ref','ui-bad')) THEN
    RAISE EXCEPTION 'LEDGER SUITE FAIL: teardown left fixtures behind';
  END IF;
END $$;

DROP TABLE IF EXISTS tests.led_ctx;

DO $$
BEGIN
  RAISE NOTICE 'LEDGER SUITE PASS: 10 behaviours + 8 negative controls verified';
END $$;
