-- ============================================
-- Finance actor attribution repair
-- ============================================
-- Proves the three finance functions that selected a non-existent `user_id`
-- column from public.get_current_staff() now work, attribute the actor to the
-- correct column and row, and keep their tenant boundary.
--
-- Defects under test (both reproduced on the full migration chain before the
-- repair; see the migration header for the referential reasoning):
--
--   1. `(select user_id from public.get_current_staff() limit 1)` raises 42703 in
--      avenize_post_journal_entry, avenize_close_fiscal_period and
--      avenize_reconcile_bank_account. get_current_staff() returns
--      (id, business_id, role).
--
--   2. journal_entries.entry_number is NOT NULL with no default and no trigger,
--      and avenize_post_journal_entry's INSERT omitted it. Defect 1 masked this,
--      because 42703 is raised while planning the INSERT, before the NOT NULL
--      check at execution. Repairing only the actor column leaves invoice
--      issuance failing with 23502.
--
-- These calls go through the functions directly rather than through
-- post_invoice_to_ledger: the trigger only exists in production, and the defect
-- is in the function body, which the fresh chain reproduces.
--
-- Actor-column contract asserted here, because a single replacement is wrong for
-- at least one caller:
--   journal_entries.posted_by                   -> staff id (FK to staff(id))
--   avenize_fiscal_periods.closed_by            -> auth user id (no FK)
--   avenize_bank_reconciliations.reconciled_by  -> auth user id (no FK)
--
-- Negative controls: running the pre-fix bodies fails ACT 1 and ACT 5/6 with
-- 42703; reverting only entry_number fails ACT 1 with 23502; using auth.uid() for
-- posted_by fails the FK in ACT 1; using a staff id for closed_by fails ACT 5's
-- attribution assertion.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/51_finance_actor_attribution.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

DO $suite$
DECLARE
  v_org_a   uuid := '51000000-0000-4000-8000-0000000000a1';
  v_biz_a   uuid := '51000000-0000-4000-8000-0000000000a2';
  v_user_a  uuid := '51000000-0000-4000-8000-0000000000a3';
  v_staff_a uuid := '51000000-0000-4000-8000-0000000000a4';
  v_org_b   uuid := '51000000-0000-4000-8000-0000000000b1';
  v_biz_b   uuid := '51000000-0000-4000-8000-0000000000b2';
  v_user_b  uuid := '51000000-0000-4000-8000-0000000000b3';
  v_staff_b uuid := '51000000-0000-4000-8000-0000000000b4';
  -- Second member of tenant A, used to perform the deactivation in ACT 7 while
  -- remaining active itself (the emitter re-checks membership).
  v_user_a2 uuid := '51000000-0000-4000-8000-0000000000a5';
  v_staff_a2 uuid := '51000000-0000-4000-8000-0000000000a6';
  v_period  uuid := '51000000-0000-4000-8000-0000000000c1';
  v_recon   uuid := '51000000-0000-4000-8000-0000000000c2';
  v_bank    uuid := '51000000-0000-4000-8000-0000000000c3';
  v_ar      uuid;
  v_rev     uuid;
  v_entry   uuid;
  v_entry2  uuid;
  v_posted_by uuid;
  v_entry_number text;
  v_lines   int;
  v_closed_by uuid;
  v_recon_by  uuid;
  v_mismatch_result boolean;
  v_blocked boolean;
  v_msg     text;
BEGIN
  -- ------------------------------------------------------------- fixtures
  DELETE FROM public.journal_lines WHERE business_id IN (v_biz_a, v_biz_b);
  DELETE FROM public.journal_entries WHERE business_id IN (v_biz_a, v_biz_b);
  DELETE FROM public.avenize_fiscal_periods WHERE business_id IN (v_biz_a, v_biz_b);
  DELETE FROM public.avenize_bank_reconciliations WHERE business_id IN (v_biz_a, v_biz_b);
  DELETE FROM public.avenize_bank_accounts WHERE business_id IN (v_biz_a, v_biz_b);
  DELETE FROM public.accounts WHERE business_id IN (v_biz_a, v_biz_b);
  DELETE FROM public.staff WHERE business_id IN (v_biz_a, v_biz_b);
  DELETE FROM public.businesses WHERE id IN (v_biz_a, v_biz_b);
  DELETE FROM auth.users WHERE id IN (v_user_a, v_user_b, v_user_a2);
  DELETE FROM public.organizations WHERE id IN (v_org_a, v_org_b);

  INSERT INTO public.organizations (id, name) VALUES (v_org_a, 'Finance Actor Org A'), (v_org_b, 'Finance Actor Org B');
  INSERT INTO public.businesses (id, name, organization_id)
    VALUES (v_biz_a, 'Finance Actor Tenant A', v_org_a), (v_biz_b, 'Finance Actor Tenant B', v_org_b);
  INSERT INTO auth.users (id, email)
    VALUES (v_user_a, 'fin-a@test.invalid'), (v_user_b, 'fin-b@test.invalid'), (v_user_a2, 'fin-a2@test.invalid');
  INSERT INTO public.staff (id, business_id, user_id, email, name, role, active, is_active, member_kind)
    VALUES (v_staff_a, v_biz_a, v_user_a, 'fin-a@test.invalid', 'Finance A Owner', 'owner', true, true, 'owner'),
           (v_staff_a2, v_biz_a, v_user_a2, 'fin-a2@test.invalid', 'Finance A Admin', 'admin', true, true, 'staff'),
           (v_staff_b, v_biz_b, v_user_b, 'fin-b@test.invalid', 'Finance B Owner', 'owner', true, true, 'owner');

  -- Deliberately distinct: proves posted_by is the staff id and closed_by is the
  -- auth user id, so a repair that used one for the other cannot pass.
  IF v_staff_a = v_user_a THEN RAISE EXCEPTION 'fixture error: staff id must differ from user id'; END IF;

  INSERT INTO public.accounts (business_id, code, name, type) VALUES (v_biz_a, '1100', 'Accounts Receivable', 'asset') RETURNING id INTO v_ar;
  INSERT INTO public.accounts (business_id, code, name, type) VALUES (v_biz_a, '4000', 'Sales Revenue', 'revenue') RETURNING id INTO v_rev;

  -- avenize_bank_reconciliations.bank_account_id has an FK to avenize_bank_accounts.
  INSERT INTO public.avenize_bank_accounts (id, business_id, name, currency)
    VALUES (v_bank, v_biz_a, 'Finance Actor Test Bank', 'NGN');

  INSERT INTO public.avenize_fiscal_periods (id, business_id, period_start, period_end, status)
    VALUES (v_period, v_biz_a, date_trunc('year', CURRENT_DATE)::date, (date_trunc('year', CURRENT_DATE) + interval '1 year - 1 day')::date, 'open');
  INSERT INTO public.avenize_bank_reconciliations
    (id, business_id, bank_account_id, statement_start, statement_end, statement_closing_balance, ledger_closing_balance, status)
    VALUES (v_recon, v_biz_a, v_bank, CURRENT_DATE, CURRENT_DATE, 500, 500, 'open');

  -- =============================================== ACT 1: journal posting
  -- This is the operation invoice issuance depends on.
  PERFORM tests.set_user(v_user_a);
  SET LOCAL ROLE authenticated;

  v_entry := public.avenize_post_journal_entry(
    v_biz_a, CURRENT_DATE, 'Invoice issued: INV-FIN-1',
    jsonb_build_array(
      jsonb_build_object('account_id', v_ar,  'debit', 250, 'credit', 0,   'description', 'Accounts receivable'),
      jsonb_build_object('account_id', v_rev, 'debit', 0,   'credit', 250, 'description', 'Sales revenue')),
    'INV-FIN-1', 'invoice', NULL, 'NGN', 'fin-1');

  RESET ROLE;
  PERFORM tests.assert_true(v_entry IS NOT NULL, 'journal posting returns an entry id (was 42703)');

  -- posted_by must be the acting staff row, not auth.uid(): the column has an FK
  -- to staff(id) and staff.id is a distinct uuid from the auth user id.
  SELECT posted_by, entry_number INTO v_posted_by, v_entry_number
    FROM public.journal_entries WHERE id = v_entry;
  PERFORM tests.assert_true(v_posted_by = v_staff_a, 'posted_by is the acting staff id (FK to staff(id))');
  PERFORM tests.assert_true(v_posted_by IS DISTINCT FROM v_user_a, 'posted_by is not the auth user id');
  PERFORM tests.assert_true(v_entry_number IS NOT NULL AND v_entry_number <> '', 'entry_number is populated (was 23502)');

  SELECT count(*) INTO v_lines FROM public.journal_lines WHERE journal_entry_id = v_entry;
  PERFORM tests.assert_true(v_lines = 2, 'both journal lines were written');

  -- The entry must balance, or the "balanced journal posting" claim is empty.
  PERFORM tests.assert_true(
    (SELECT sum(debit) = sum(credit) FROM public.journal_lines WHERE journal_entry_id = v_entry),
    'journal entry is balanced');

  -- ------------------------------------------------------- ACT 2: idempotency
  PERFORM tests.set_user(v_user_a);
  SET LOCAL ROLE authenticated;
  v_entry2 := public.avenize_post_journal_entry(
    v_biz_a, CURRENT_DATE, 'Invoice issued: INV-FIN-1 (retry)',
    jsonb_build_array(
      jsonb_build_object('account_id', v_ar,  'debit', 250, 'credit', 0,   'description', 'Accounts receivable'),
      jsonb_build_object('account_id', v_rev, 'debit', 0,   'credit', 250, 'description', 'Sales revenue')),
    'INV-FIN-1', 'invoice', NULL, 'NGN', 'fin-1');
  RESET ROLE;
  PERFORM tests.assert_true(v_entry2 = v_entry, 'replaying the same idempotency key returns the original entry');
  -- The function stores coalesce(p_idempotency_key, p_reference) in `reference`, so
  -- the idempotency key is the value that must appear exactly once.
  PERFORM tests.assert_true(
    (SELECT count(*) = 1 FROM public.journal_entries WHERE business_id = v_biz_a),
    'no duplicate journal entry was created');
  PERFORM tests.assert_true(
    (SELECT reference = 'fin-1' FROM public.journal_entries WHERE id = v_entry),
    'the idempotency key is recorded as the entry reference');

  -- ------------------------------------------- ACT 3: unbalanced is rejected
  PERFORM tests.set_user(v_user_a);
  SET LOCAL ROLE authenticated;
  v_blocked := false;
  BEGIN
    PERFORM public.avenize_post_journal_entry(
      v_biz_a, CURRENT_DATE, 'unbalanced',
      jsonb_build_array(
        jsonb_build_object('account_id', v_ar,  'debit', 100, 'credit', 0),
        jsonb_build_object('account_id', v_rev, 'debit', 0,   'credit', 90)),
      'FIN-UNBALANCED', 'invoice', NULL, 'NGN', 'fin-unbalanced');
  EXCEPTION WHEN OTHERS THEN v_blocked := true; v_msg := sqlerrm;
  END;
  RESET ROLE;
  PERFORM tests.assert_true(v_blocked, 'an unbalanced journal is rejected');

  -- --------------------------------------- ACT 4: cross-tenant is refused
  PERFORM tests.set_user(v_user_a);
  SET LOCAL ROLE authenticated;
  v_blocked := false; v_msg := NULL;
  BEGIN
    PERFORM public.avenize_post_journal_entry(
      v_biz_b, CURRENT_DATE, 'cross-tenant',
      jsonb_build_array(
        jsonb_build_object('account_id', v_ar,  'debit', 100, 'credit', 0),
        jsonb_build_object('account_id', v_rev, 'debit', 0,   'credit', 100)),
      'FIN-CROSS', 'invoice', NULL, 'NGN', 'fin-cross');
  EXCEPTION WHEN OTHERS THEN v_blocked := true; v_msg := sqlerrm;
  END;
  RESET ROLE;
  PERFORM tests.assert_true(v_blocked, 'tenant-A owner cannot post into tenant B');
  PERFORM tests.assert_true(
    (SELECT count(*) = 0 FROM public.journal_entries WHERE business_id = v_biz_b),
    'nothing was written into tenant B');

  -- An unauthenticated caller must not post either.
  PERFORM set_config('request.jwt.claims', '{}', false);
  SET LOCAL ROLE authenticated;
  v_blocked := false;
  BEGIN
    PERFORM public.avenize_post_journal_entry(
      v_biz_a, CURRENT_DATE, 'no session',
      jsonb_build_array(
        jsonb_build_object('account_id', v_ar,  'debit', 100, 'credit', 0),
        jsonb_build_object('account_id', v_rev, 'debit', 0,   'credit', 100)),
      'FIN-NOSESSION', 'invoice', NULL, 'NGN', 'fin-nosession');
  EXCEPTION WHEN OTHERS THEN v_blocked := true;
  END;
  RESET ROLE;
  PERFORM tests.assert_true(v_blocked, 'a session with no subject cannot post');

  -- ============================================ ACT 5: fiscal period close
  PERFORM tests.set_user(v_user_a);
  SET LOCAL ROLE authenticated;
  v_blocked := false;
  BEGIN
    PERFORM public.avenize_close_fiscal_period(v_biz_a, v_period);
  EXCEPTION WHEN OTHERS THEN v_blocked := true; v_msg := sqlerrm;
  END;
  RESET ROLE;
  PERFORM tests.assert_true(NOT v_blocked, 'fiscal period close succeeds (was 42703)');

  SELECT closed_by INTO v_closed_by FROM public.avenize_fiscal_periods WHERE id = v_period;
  PERFORM tests.assert_true(
    (SELECT status = 'closed' FROM public.avenize_fiscal_periods WHERE id = v_period),
    'fiscal period is closed');
  PERFORM tests.assert_true(v_closed_by = v_user_a, 'closed_by is the acting auth user id');

  -- Cross-tenant close must be refused.
  PERFORM tests.set_user(v_user_b);
  SET LOCAL ROLE authenticated;
  v_blocked := false;
  BEGIN
    PERFORM public.avenize_close_fiscal_period(v_biz_a, v_period);
  EXCEPTION WHEN OTHERS THEN v_blocked := true;
  END;
  RESET ROLE;
  PERFORM tests.assert_true(v_blocked, 'tenant-B owner cannot close tenant-A period');

  -- ============================================= ACT 6: bank reconciliation
  PERFORM tests.set_user(v_user_a);
  SET LOCAL ROLE authenticated;
  v_blocked := false;
  BEGIN
    PERFORM public.avenize_reconcile_bank_account(v_biz_a, v_recon);
  EXCEPTION WHEN OTHERS THEN v_blocked := true; v_msg := sqlerrm;
  END;
  RESET ROLE;
  PERFORM tests.assert_true(NOT v_blocked, 'bank reconciliation succeeds (was 42703)');

  SELECT reconciled_by INTO v_recon_by FROM public.avenize_bank_reconciliations WHERE id = v_recon;
  PERFORM tests.assert_true(
    (SELECT status = 'reconciled' FROM public.avenize_bank_reconciliations WHERE id = v_recon),
    'reconciliation with zero difference is marked reconciled');
  PERFORM tests.assert_true(v_recon_by = v_user_a, 'reconciled_by is the acting auth user id');
  -- difference is `generated always as (statement_closing_balance - ledger_closing_balance)`.
  -- The pre-fix body assigned it, which Postgres rejects with 428C9.
  PERFORM tests.assert_true(
    (SELECT difference = 0 FROM public.avenize_bank_reconciliations WHERE id = v_recon),
    'the generated difference column is derived, not written');

  -- The mismatch path is the one that previously wrote status='exception', which
  -- avenize_bank_reconciliations_status_check forbids. It must not raise, must
  -- return false, and must not leave a status outside the allowed set.
  UPDATE public.avenize_bank_reconciliations
    SET statement_closing_balance = 750, ledger_closing_balance = 500
    WHERE id = v_recon;
  PERFORM tests.set_user(v_user_a);
  SET LOCAL ROLE authenticated;
  v_blocked := false;
  v_mismatch_result := NULL;
  BEGIN
    v_mismatch_result := public.avenize_reconcile_bank_account(v_biz_a, v_recon);
  EXCEPTION WHEN OTHERS THEN v_blocked := true; v_msg := sqlerrm;
  END;
  RESET ROLE;
  PERFORM tests.assert_true(NOT v_blocked, 'the mismatch path does not raise: ' || coalesce(v_msg, 'ok'));
  PERFORM tests.assert_true(v_mismatch_result = false, 'a reconciliation with a non-zero difference returns false');
  PERFORM tests.assert_true(
    (SELECT status = 'open' FROM public.avenize_bank_reconciliations WHERE id = v_recon),
    'a mismatched reconciliation stays open, not an invented status');
  PERFORM tests.assert_true(
    (SELECT difference = 250 FROM public.avenize_bank_reconciliations WHERE id = v_recon),
    'the generated difference tracks the balances');
  UPDATE public.avenize_bank_reconciliations
    SET statement_closing_balance = 500, ledger_closing_balance = 500
    WHERE id = v_recon;

  PERFORM tests.set_user(v_user_b);
  SET LOCAL ROLE authenticated;
  v_blocked := false;
  BEGIN
    PERFORM public.avenize_reconcile_bank_account(v_biz_a, v_recon);
  EXCEPTION WHEN OTHERS THEN v_blocked := true;
  END;
  RESET ROLE;
  PERFORM tests.assert_true(v_blocked, 'tenant-B owner cannot reconcile tenant-A account');

  -- ============================================== ACT 7: inactive staff denial
  -- Deactivating a staff row fires emit_staff_event(), which calls
  -- emit_business_event() and re-checks membership against the session claims, so
  -- the deactivation is performed by the second (still active) tenant-A member.
  PERFORM tests.set_user(v_user_a2);
  UPDATE public.staff SET active = false, is_active = false WHERE id = v_staff_a;
  PERFORM tests.set_user(v_user_a);
  SET LOCAL ROLE authenticated;
  v_blocked := false;
  BEGIN
    PERFORM public.avenize_post_journal_entry(
      v_biz_a, CURRENT_DATE, 'inactive',
      jsonb_build_array(
        jsonb_build_object('account_id', v_ar,  'debit', 100, 'credit', 0),
        jsonb_build_object('account_id', v_rev, 'debit', 0,   'credit', 100)),
      'FIN-INACTIVE', 'invoice', NULL, 'NGN', 'fin-inactive');
  EXCEPTION WHEN OTHERS THEN v_blocked := true;
  END;
  RESET ROLE;
  PERFORM tests.assert_true(v_blocked, 'an inactive staff member cannot post');
  UPDATE public.staff SET active = true, is_active = true WHERE id = v_staff_a;
END
$suite$;

ROLLBACK;
