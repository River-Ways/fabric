-- Journal posting idempotency contract tests.
-- Run only after the full migration chain on a disposable database:
-- psql -v ON_ERROR_STOP=1 -f tests/database/47_journal_posting_idempotency.sql
-- Fixtures are synthetic and the transaction is rolled back at the end.

\set ON_ERROR_STOP on
BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

-- Deterministic, isolated tenant fixtures.
INSERT INTO auth.users (id,email) VALUES
 ('a4710000-0000-0000-0000-000000000001','journal-a@lab.invalid'),
 ('b4710000-0000-0000-0000-000000000001','journal-b@lab.invalid')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id,name,created_at,updated_at) VALUES
 ('a4710000-0000-0000-0000-000000000010','Journal Lab A',now(),now()),
 ('b4710000-0000-0000-0000-000000000010','Journal Lab B',now(),now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id,name,base_currency,organization_id,entity_type) VALUES
 ('a4710000-0000-0000-0000-000000000020','Journal Lab A','NGN','a4710000-0000-0000-0000-000000000010','company'),
 ('b4710000-0000-0000-0000-000000000020','Journal Lab B','NGN','b4710000-0000-0000-0000-000000000010','company')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id,business_id,user_id,name,email,role) VALUES
 ('a4710000-0000-0000-0000-000000000030','a4710000-0000-0000-0000-000000000020','a4710000-0000-0000-0000-000000000001','Journal Lab A Owner','journal-a@lab.invalid','owner'),
 ('b4710000-0000-0000-0000-000000000030','b4710000-0000-0000-0000-000000000020','b4710000-0000-0000-0000-000000000001','Journal Lab B Owner','journal-b@lab.invalid','owner')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.accounts (id,business_id,code,name,type,is_active,currency) VALUES
 ('a4710000-0000-0000-0000-000000000041','a4710000-0000-0000-0000-000000000020','LAB-CASH','Lab Cash','asset',true,'NGN'),
 ('a4710000-0000-0000-0000-000000000042','a4710000-0000-0000-0000-000000000020','LAB-REVENUE','Lab Revenue','income',true,'NGN'),
 ('b4710000-0000-0000-0000-000000000041','b4710000-0000-0000-0000-000000000020','LAB-B-CASH','Lab B Cash','asset',true,'NGN')
ON CONFLICT (id) DO NOTHING;

-- Run as authenticated tenant A so the SECURITY INVOKER and staff boundary
-- are exercised, not bypassed by the migration/test owner.
SELECT set_config('request.jwt.claims',
  '{"sub":"a4710000-0000-0000-0000-000000000001","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;

CREATE TEMP TABLE journal_lab_results (
  first_id uuid,
  replay_id uuid,
  conflicting_payload_id uuid
) ON COMMIT DROP;

DO $$
DECLARE
  v_first uuid;
  v_replay uuid;
  v_conflict uuid;
  v_headers integer;
  v_lines integer;
  v_debit numeric;
  v_credit numeric;
BEGIN
  v_first := public.avenize_post_journal_entry(
    'a4710000-0000-0000-0000-000000000020',
    current_date, 'Idempotency lab first request',
    jsonb_build_array(
      jsonb_build_object('account_id','a4710000-0000-0000-0000-000000000041','debit',125,'credit',0),
      jsonb_build_object('account_id','a4710000-0000-0000-0000-000000000042','debit',0,'credit',125)
    ),
    'lab-ref-001','lab-test',null,'NGN','lab-key-001'
  );

  v_replay := public.avenize_post_journal_entry(
    'a4710000-0000-0000-0000-000000000020',
    current_date, 'Idempotency lab first request',
    jsonb_build_array(
      jsonb_build_object('account_id','a4710000-0000-0000-0000-000000000041','debit',125,'credit',0),
      jsonb_build_object('account_id','a4710000-0000-0000-0000-000000000042','debit',0,'credit',125)
    ),
    'lab-ref-001','lab-test',null,'NGN','lab-key-001'
  );
  IF v_replay IS DISTINCT FROM v_first THEN
    RAISE EXCEPTION 'FAIL: identical retry returned a different journal ID';
  END IF;

  -- Deliberately alter amount, date, description and currency but reuse key.
  -- Current function returns the old ID. Record this observable contract:
  -- it does NOT prove that the new payload was accepted or compared.
  v_conflict := public.avenize_post_journal_entry(
    'a4710000-0000-0000-0000-000000000020',
    current_date + 1, 'DIFFERENT payload under same key',
    jsonb_build_array(
      jsonb_build_object('account_id','a4710000-0000-0000-0000-000000000041','debit',900,'credit',0),
      jsonb_build_object('account_id','a4710000-0000-0000-0000-000000000042','debit',0,'credit',900)
    ),
    'different-ref','lab-test',null,'USD','lab-key-001'
  );
  IF v_conflict IS DISTINCT FROM v_first THEN
    RAISE EXCEPTION 'Unexpected contract: conflicting key did not resolve to original journal';
  END IF;

  SELECT count(*) INTO v_headers FROM public.journal_entries
   WHERE id = v_first AND business_id='a4710000-0000-0000-0000-000000000020';
  SELECT count(*), coalesce(sum(debit),0), coalesce(sum(credit),0)
    INTO v_lines,v_debit,v_credit FROM public.journal_lines WHERE journal_entry_id=v_first;
  IF v_headers <> 1 OR v_lines <> 2 OR v_debit <> 125 OR v_credit <> 125 THEN
    RAISE EXCEPTION 'FAIL: replay/conflicting payload changed ledger shape (headers %, lines %, debit %, credit %)',
      v_headers,v_lines,v_debit,v_credit;
  END IF;
  RAISE NOTICE 'PASS: first post + identical replay; one header/two balanced lines';
  RAISE WARNING 'CONTRACT OBSERVED: same key with changed payload silently returns original ID; request fingerprint/conflict semantics are not enforced';
END $$;

-- Cross-tenant denial: tenant A cannot post into tenant B even with B's real
-- business/account identifiers.
DO $$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM public.avenize_post_journal_entry(
      'b4710000-0000-0000-0000-000000000020',
      current_date,'Cross tenant attempt',
      jsonb_build_array(
        jsonb_build_object('account_id','b4710000-0000-0000-0000-000000000041','debit',10,'credit',0),
        jsonb_build_object('account_id','b4710000-0000-0000-0000-000000000041','debit',0,'credit',10)
      ),
      'cross-tenant-ref','lab-test',null,'NGN','cross-tenant-key'
    );
  EXCEPTION WHEN OTHERS THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: cross-tenant journal posting was allowed'; END IF;
  RAISE NOTICE 'PASS: tenant A denied access to tenant B journal posting';
END $$;

RESET ROLE;
ROLLBACK;
