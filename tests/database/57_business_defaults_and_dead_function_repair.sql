-- ============================================================================
-- 57 — the production-only `on_business_created_defaults` trigger is preserved,
--      and the two dead-function bugs found beside it are repaired
-- ============================================================================
-- WHY THIS EXISTS
-- A catalog comparison showed 47 production triggers absent from the release
-- candidate. Most are redundant, but two carry behaviour, and a name comparison
-- cannot decide whether dropping them is safe. This suite covers the one whose
-- effect is a launch blocker.
--
--   on_business_created_defaults -> public.handle_new_business_defaults()
--
--   Production seeds three rows when a business is created:
--   business_entitlements, business_branding and a default 7.5% Nigeria VAT row.
--   Measured: production 1/1/1, candidate 0/0/0. The candidate defines the
--   function verbatim but never attaches it, and its business-creation RPC
--   create_business_and_owner() does not seed the rows itself.
--
--   The consequence is not cosmetic. get_effective_business_entitlement() returns
--   {"authorized": false} when no entitlement row exists, useToolAccess sets
--   hasAccess false, and useTeamLimit keeps its default. A brand-new customer
--   therefore has core navigation denied and a wrong team limit until the first
--   payment happens to write a row. That breaks the customer journey BEFORE
--   checkout.
--
-- The same investigation found two function bugs. Neither is reachable from a
-- customer journey, because the only caller is a trigger production has never
-- fired successfully and the candidate never attached. They are covered here
-- because the migration repairs them and the repair must not regress.
--
--   avenize_post_journal_entry: production selects a non-existent column,
--     `select user_id from public.get_current_staff()`; get_current_staff
--     returns (id, business_id, role). Any call raises
--     `column "user_id" does not exist`.
--
--   avenize_post_invoice_to_ledger: assigns the whole get_current_staff() row to
--     a uuid (`v_staff_id := public.get_current_staff()`), which raises
--     `invalid input syntax for type uuid: "(...)"`, and falls back to
--     v_invoice.issued_at, a column the candidate's invoices table does not have.
--
-- GROUP 7 is the negative control: it drops the trigger inside the transaction
-- and shows GROUP 2's assertion then fails, so GROUP 2 cannot pass vacuously.
--
-- Every assertion fails loudly. Run with ON_ERROR_STOP=1.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/57_business_defaults_and_dead_function_repair.sql
-- ============================================================================

\set ON_ERROR_STOP on

BEGIN;

-- ---------------------------------------------------------------------------
-- GROUP 1 — the tested precondition: the trigger is attached
-- ---------------------------------------------------------------------------
DO $g1$
DECLARE
  v_trigger int;
  v_function int;
BEGIN
  SELECT count(*) INTO v_trigger
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_proc p ON p.oid = t.tgfoid
   WHERE c.relname = 'businesses'
     AND p.proname = 'handle_new_business_defaults'
     AND NOT t.tgisinternal;

  IF v_trigger <> 1 THEN
    RAISE EXCEPTION 'PRECONDITION FAIL: businesses carries % on_business_created_defaults trigger(s), expected 1. The defaults trigger is missing, so new customers get no entitlement row and are denied access.', v_trigger;
  END IF;

  SELECT count(*) INTO v_function
    FROM pg_proc
   WHERE proname = 'handle_new_business_defaults';

  IF v_function <> 1 THEN
    RAISE EXCEPTION 'PRECONDITION FAIL: handle_new_business_defaults() count is %, expected 1', v_function;
  END IF;

  RAISE NOTICE 'ok: on_business_created_defaults is attached to businesses';
END
$g1$;

-- ---------------------------------------------------------------------------
-- GROUP 2 — creating a business seeds all three defaults
-- ---------------------------------------------------------------------------
DO $g2$
DECLARE
  v_biz   uuid := 'f7000000-0000-0000-0000-000000000001';
  v_ent   int;
  v_brand int;
  v_tax   int;
  v_rate  numeric;
BEGIN
  INSERT INTO public.businesses (id, name) VALUES (v_biz, 'Defaults Probe Co');

  SELECT count(*) INTO v_ent   FROM public.business_entitlements WHERE business_id = v_biz;
  SELECT count(*) INTO v_brand FROM public.business_branding     WHERE business_id = v_biz;
  SELECT count(*), max(rate_percentage) INTO v_tax, v_rate
    FROM public.tax_configurations WHERE business_id = v_biz AND is_active;

  IF v_ent <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: business_entitlements has % rows, expected 1 — the entitlement gate is missing, so the customer is denied access', v_ent;
  END IF;
  IF v_brand <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: business_branding has % rows, expected 1', v_brand;
  END IF;
  IF v_tax <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: tax_configurations has % active rows, expected 1', v_tax;
  END IF;
  IF v_rate IS DISTINCT FROM 7.5 THEN
    RAISE EXCEPTION 'TEST FAIL: default VAT rate is %, expected 7.5', v_rate;
  END IF;

  RAISE NOTICE 'ok: business creation seeded entitlements=1, branding=1, VAT=1 at 7.5%%';
END
$g2$;

-- ---------------------------------------------------------------------------
-- GROUP 3 — the seeded entitlement authorizes the owner
-- ---------------------------------------------------------------------------
-- This is why GROUP 2 matters: the gate reads this row.
DO $g3$
DECLARE
  v_uid  uuid := 'f7000000-0000-0000-0000-000000000002';
  v_biz  uuid := 'f7000000-0000-0000-0000-000000000003';
  v_eff  jsonb;
  v_plan text;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (v_uid, 'defaults-probe@example.com');
  INSERT INTO public.businesses (id, name) VALUES (v_biz, 'Defaults Gate Co');
  INSERT INTO public.staff (id, business_id, user_id, name, email, role, is_active)
  VALUES ('f7000000-0000-0000-0000-000000000004', v_biz, v_uid, 'Owner',
          'defaults-probe@example.com', 'owner', true);

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);

  SET LOCAL ROLE authenticated;
  SELECT public.get_effective_business_entitlement(v_biz) INTO v_eff;
  RESET ROLE;

  IF v_eff IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: get_effective_business_entitlement returned NULL';
  END IF;
  IF (v_eff ->> 'authorized')::boolean IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: a freshly created business is not authorized: %', v_eff;
  END IF;

  SELECT plan INTO v_plan FROM public.business_entitlements WHERE business_id = v_biz;
  IF v_plan IS DISTINCT FROM 'free' THEN
    RAISE EXCEPTION 'TEST FAIL: a new business is on plan %, expected free until payment', v_plan;
  END IF;

  RAISE NOTICE 'ok: a freshly created business is authorized on the free plan';
END
$g3$;

-- ---------------------------------------------------------------------------
-- GROUP 4 — the journal-entry RPC no longer selects a non-existent column
-- ---------------------------------------------------------------------------
DO $g4$
DECLARE
  v_src text;
BEGIN
  SELECT prosrc INTO v_src
    FROM pg_proc
   WHERE proname = 'avenize_post_journal_entry'
     AND pronamespace = 'public'::regnamespace
   LIMIT 1;

  IF v_src IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: avenize_post_journal_entry is missing';
  END IF;

  IF v_src LIKE '%select user_id from public.get_current_staff()%' THEN
    RAISE EXCEPTION 'TEST FAIL: avenize_post_journal_entry still selects a user_id column that get_current_staff() does not return; any call raises `column "user_id" does not exist`';
  END IF;

  RAISE NOTICE 'ok: avenize_post_journal_entry no longer selects a non-existent user_id';
END
$g4$;

-- ---------------------------------------------------------------------------
-- GROUP 5 — the invoice-posting RPC executes and posts one balanced entry
-- ---------------------------------------------------------------------------
DO $g5$
DECLARE
  v_uid     uuid := 'f7000000-0000-0000-0000-000000000005';
  v_biz     uuid;
  v_inv     uuid := 'f7000000-0000-0000-0000-000000000007';
  v_ar      uuid;
  v_rev     uuid;
  v_journal uuid;
  v_entries int;
  v_lines   int;
  v_debit   numeric;
  v_credit  numeric;
BEGIN
  -- Sign up through the same RPC the app uses, so the staff row is created with
  -- the membership the access assertions require.
  INSERT INTO auth.users (id, email) VALUES (v_uid, 'ledger-probe@example.com');

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);

  SET LOCAL ROLE authenticated;
  SELECT p_business_id INTO v_biz FROM public.create_business_and_owner('Ledger Probe Co');
  RESET ROLE;

  IF v_biz IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: create_business_and_owner returned a NULL business id';
  END IF;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);

  SET LOCAL ROLE authenticated;
  PERFORM public.ensure_business_default_accounts(v_biz, 'NGN');

  SELECT id INTO v_ar  FROM public.accounts WHERE business_id = v_biz AND code = '1100' LIMIT 1;
  SELECT id INTO v_rev FROM public.accounts WHERE business_id = v_biz AND code = '4000' LIMIT 1;

  IF v_ar IS NULL OR v_rev IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: default accounts 1100/4000 were not created';
  END IF;

  INSERT INTO public.invoices
    (id, business_id, invoice_number, client_name, total, subtotal, vat_amount, wht_amount,
     status, currency, issue_date)
  VALUES (v_inv, v_biz, 'LEDGER-PROBE-57', 'Probe Client', 1000, 1000, 0, 0,
          'sent', 'NGN', current_date);

  -- Before the repair this raised `invalid input syntax for type uuid: "(...)"`.
  SELECT public.avenize_post_invoice_to_ledger(v_biz, v_inv, v_ar, v_rev, NULL, NULL,
                                               'ledger-probe-57') INTO v_journal;
  RESET ROLE;

  IF v_journal IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: avenize_post_invoice_to_ledger returned NULL instead of a journal id';
  END IF;

  SELECT count(*) INTO v_entries FROM public.journal_entries WHERE id = v_journal;
  IF v_entries <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: the returned journal id matches % entries, expected 1', v_entries;
  END IF;

  SELECT count(*), coalesce(sum(debit),0), coalesce(sum(credit),0)
    INTO v_lines, v_debit, v_credit
    FROM public.journal_lines WHERE journal_entry_id = v_journal;

  IF v_lines < 2 THEN
    RAISE EXCEPTION 'TEST FAIL: the entry has % lines, expected at least 2 (AR debit, revenue credit)', v_lines;
  END IF;
  IF v_debit <> v_credit THEN
    RAISE EXCEPTION 'TEST FAIL: the entry does not balance: debits % vs credits %', v_debit, v_credit;
  END IF;
  IF v_debit <> 1000 THEN
    RAISE EXCEPTION 'TEST FAIL: the entry totals %, expected 1000', v_debit;
  END IF;

  RAISE NOTICE 'ok: invoice posting ran and produced one balanced entry (% lines, debit=credit=%)',
    v_lines, v_debit;
END
$g5$;

-- ---------------------------------------------------------------------------
-- GROUP 6 — posting is idempotent on the supplied key
-- ---------------------------------------------------------------------------
DO $g6$
DECLARE
  v_uid     uuid := 'f7000000-0000-0000-0000-000000000009';
  v_biz     uuid;
  v_inv     uuid := 'f7000000-0000-0000-0000-00000000000b';
  v_ar      uuid;
  v_rev     uuid;
  v_first   uuid;
  v_second  uuid;
  v_entries int;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (v_uid, 'idem-probe@example.com');

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);

  SET LOCAL ROLE authenticated;
  SELECT p_business_id INTO v_biz FROM public.create_business_and_owner('Idempotency Probe Co');
  RESET ROLE;

  IF v_biz IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: create_business_and_owner returned a NULL business id';
  END IF;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);

  SET LOCAL ROLE authenticated;
  PERFORM public.ensure_business_default_accounts(v_biz, 'NGN');
  SELECT id INTO v_ar  FROM public.accounts WHERE business_id = v_biz AND code = '1100' LIMIT 1;
  SELECT id INTO v_rev FROM public.accounts WHERE business_id = v_biz AND code = '4000' LIMIT 1;

  INSERT INTO public.invoices
    (id, business_id, invoice_number, client_name, total, subtotal, vat_amount, wht_amount,
     status, currency, issue_date)
  VALUES (v_inv, v_biz, 'IDEM-PROBE-57', 'Probe Client', 2500, 2500, 0, 0,
          'sent', 'NGN', current_date);

  SELECT public.avenize_post_invoice_to_ledger(v_biz, v_inv, v_ar, v_rev, NULL, NULL,
                                               'idem-key-57') INTO v_first;
  SELECT public.avenize_post_invoice_to_ledger(v_biz, v_inv, v_ar, v_rev, NULL, NULL,
                                               'idem-key-57') INTO v_second;
  RESET ROLE;

  SELECT count(*) INTO v_entries FROM public.journal_entries WHERE business_id = v_biz;
  IF v_entries <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: posting twice on the same key produced % entries, expected 1', v_entries;
  END IF;
  IF v_first IS DISTINCT FROM v_second THEN
    RAISE EXCEPTION 'TEST FAIL: the same key returned different journal ids (% vs %)', v_first, v_second;
  END IF;

  RAISE NOTICE 'ok: posting twice on one key produced one entry and the same id';
END
$g6$;

-- ---------------------------------------------------------------------------
-- GROUP 7 — NEGATIVE CONTROL: GROUP 2's assertion detects the trigger's absence
-- ---------------------------------------------------------------------------
DO $g7$
DECLARE
  v_biz uuid := 'f7000000-0000-0000-0000-00000000000d';
  v_ent int;
BEGIN
  DROP TRIGGER on_business_created_defaults ON public.businesses;

  INSERT INTO public.businesses (id, name) VALUES (v_biz, 'Control Probe Co');

  SELECT count(*) INTO v_ent FROM public.business_entitlements WHERE business_id = v_biz;

  IF v_ent <> 0 THEN
    RAISE EXCEPTION 'NEGATIVE CONTROL FAIL: with the trigger dropped, % entitlement rows were created, so GROUP 2 does not measure the trigger', v_ent;
  END IF;

  RAISE NOTICE 'ok: negative control — with the trigger dropped, no entitlement row is created, so GROUP 2 measures the trigger';
END
$g7$;

ROLLBACK;
