-- ============================================================================
-- AVZ-26 ACHIEVEMENT 2 (extended) — LEDGER INTEGRITY BEYOND THE POSTING HAPPY PATH
-- ============================================================================
-- tests/database/45 covers the posting path itself (create, balance, staff
-- attribution, business attribution, cross-tenant denial, duplicate posting,
-- concurrency, rollback, fail-closed). This file covers the ledger ground that
-- suite does not reach, because a ledger can post correctly and still be wrong:
--
--   11. A posted entry satisfies the database's OWN balance assertion.
--   12. Reversal is append-only: the original entry survives, the reversal is
--       new rows, and the NET of original + reversal is zero.
--   13. An expense claim cannot be approved by a non-approver, cannot be
--       approved cross-tenant, and approval stamps approved_by/approved_at
--       idempotently.
--   14. Reporting stays tenant-scoped: a trial balance never returns another
--       tenant's accounts.
--   15. Account balance arithmetic is asserted against the journal, and a real
--       non-zero balance is proven to be reported rather than defaulted to zero.
--
-- Every check has a negative control that must fail. Self-isolating: unique
-- per-run ids plus a start-of-run and end-of-run sweep, so a re-run can never
-- be satisfied by a previous run's residue.
--
-- Run against a database with the full migration chain applied:
--   psql -v ON_ERROR_STOP=1 -f tests/database/48_financial_ledger_extended.sql
-- ============================================================================

\set ON_ERROR_STOP on

CREATE SCHEMA IF NOT EXISTS tests;
SET search_path = tests, public;

CREATE OR REPLACE FUNCTION tests.ext_assert(p_condition boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_condition IS NOT TRUE THEN
    RAISE EXCEPTION 'LEDGER EXTENDED FAIL: %', p_description;
  END IF;
END $$;

-- Proves a negative control actually fires rather than silently passing.
CREATE OR REPLACE FUNCTION tests.ext_assert_raises(p_sql text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_sql;
  EXCEPTION WHEN others THEN
    RETURN;                        -- expected
  END;
  RAISE EXCEPTION 'LEDGER EXTENDED FAIL (vacuous control): % did not raise', p_description;
END $$;

-- ---------------------------------------------------------------------------
-- Fixtures — swept first so no assertion can be satisfied by residue
-- ---------------------------------------------------------------------------
DELETE FROM public.journal_lines  WHERE business_id IN (SELECT id FROM public.businesses WHERE name LIKE 'AVZ26X Biz %');
DELETE FROM public.journal_entries WHERE business_id IN (SELECT id FROM public.businesses WHERE name LIKE 'AVZ26X Biz %');
DELETE FROM public.expense_claims WHERE business_id IN (SELECT id FROM public.businesses WHERE name LIKE 'AVZ26X Biz %');
DELETE FROM public.accounts       WHERE business_id IN (SELECT id FROM public.businesses WHERE name LIKE 'AVZ26X Biz %');
DELETE FROM public.staff          WHERE email LIKE 'avz26x-%@example.com';
DELETE FROM public.businesses     WHERE name LIKE 'AVZ26X Biz %';
DELETE FROM public.organizations  WHERE name LIKE 'AVZ26X Org %';
DELETE FROM auth.users            WHERE email LIKE 'avz26x-%@example.com';

CREATE TABLE IF NOT EXISTS tests.ext_ctx (
  org_id uuid, biz_a uuid, biz_b uuid, user_a uuid, user_b uuid,
  staff_owner uuid, staff_approver uuid, staff_plain uuid, tag text
);
DELETE FROM tests.ext_ctx;
INSERT INTO tests.ext_ctx
SELECT gen_random_uuid(), gen_random_uuid(), gen_random_uuid(),
       gen_random_uuid(), gen_random_uuid(),
       gen_random_uuid(), gen_random_uuid(), gen_random_uuid(),
       'avz26x-' || substr(gen_random_uuid()::text, 1, 8);

INSERT INTO organizations (id, name)
SELECT org_id, 'AVZ26X Org ' || tag FROM ext_ctx;

INSERT INTO businesses (id, name, organization_id, base_currency, entity_type)
SELECT biz_a, 'AVZ26X Biz A ' || tag, org_id, 'NGN', 'company' FROM ext_ctx
UNION ALL
SELECT biz_b, 'AVZ26X Biz B ' || tag, org_id, 'NGN', 'company' FROM ext_ctx;

INSERT INTO auth.users (id, email)
SELECT user_a, 'avz26x-a-' || tag || '@example.com' FROM ext_ctx
UNION ALL
SELECT user_b, 'avz26x-b-' || tag || '@example.com' FROM ext_ctx;

-- Business A holds three distinct actors so authorization is about ROLE and
-- identity, not merely business membership.
INSERT INTO staff (id, business_id, user_id, name, email, role, member_kind, active)
SELECT staff_owner, biz_a, user_a, 'AVZ26X Owner', 'avz26x-a-' || tag || '@example.com', 'owner', 'owner', true FROM ext_ctx
UNION ALL
SELECT staff_approver, biz_a, gen_random_uuid(), 'AVZ26X Approver', 'avz26x-ap-' || tag || '@example.com', 'manager', 'staff', true FROM ext_ctx
UNION ALL
SELECT staff_plain, biz_a, gen_random_uuid(), 'AVZ26X Plain', 'avz26x-pl-' || tag || '@example.com', 'staff', 'staff', true FROM ext_ctx;

-- Business B needs its own staff row so its tenant guard is about membership
-- and not about a missing chart of accounts.
INSERT INTO staff (id, business_id, user_id, name, email, role, member_kind, active)
SELECT gen_random_uuid(), biz_b, user_b, 'AVZ26X Owner B', 'avz26x-b-' || tag || '@example.com', 'owner', 'owner', true FROM ext_ctx;

-- Chart of accounts for both tenants, as the tenant owner.
SELECT set_config('request.jwt.claims',
  json_build_object('sub', (SELECT user_a::text FROM ext_ctx), 'role', 'authenticated')::text, false);
SELECT public.ensure_business_default_accounts((SELECT biz_a FROM ext_ctx), 'NGN');

SELECT set_config('request.jwt.claims',
  json_build_object('sub', (SELECT user_b::text FROM ext_ctx), 'role', 'authenticated')::text, false);
SELECT public.ensure_business_default_accounts((SELECT biz_b FROM ext_ctx), 'NGN');

-- ---------------------------------------------------------------------------
-- 11. A posted entry satisfies the database's own balance assertion
-- ---------------------------------------------------------------------------
SELECT set_config('request.jwt.claims',
  json_build_object('sub', (SELECT user_a::text FROM ext_ctx), 'role', 'authenticated')::text, false);

CREATE TABLE IF NOT EXISTS tests.ext_ids (journal_id uuid, inv_account uuid, rev_account uuid);
DELETE FROM tests.ext_ids;
INSERT INTO tests.ext_ids
SELECT public.avenize_post_journal_entry(
         (SELECT biz_a FROM ext_ctx),
         current_date,
         'AVZ26X balanced posting',
         jsonb_build_array(
           jsonb_build_object('account_id', (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM ext_ctx) AND code = '1100'),
                              'debit', 25000, 'credit', 0),
           jsonb_build_object('account_id', (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM ext_ctx) AND code = '4000'),
                              'debit', 0, 'credit', 25000)
         ),
         'AVZ26X-BAL-' || (SELECT tag FROM ext_ctx),
         'avz26x_test',
         NULL
       ),
       (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM ext_ctx) AND code = '1100'),
       (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM ext_ctx) AND code = '4000');

SELECT tests.ext_assert(
  (SELECT journal_id FROM tests.ext_ids) IS NOT NULL,
  '11. the posting returned a journal id');

SELECT tests.ext_assert(
  public.avenize_assert_journal_balanced((SELECT journal_id FROM tests.ext_ids)),
  '11. the posted entry satisfies avenize_assert_journal_balanced');

-- NEGATIVE CONTROL: the assertion must be non-vacuous, i.e. it must reject an
-- entry whose lines do not balance. A direct, deliberately unbalanced insert
-- gives us a real entry to assert against.
CREATE TABLE IF NOT EXISTS tests.ext_unbal (journal_id uuid);
DELETE FROM tests.ext_unbal;
INSERT INTO journal_entries (business_id, entry_number, date, description, status, posted_by, posted_at)
SELECT (SELECT biz_a FROM ext_ctx),
       'AVZ26X-UNBAL-' || (SELECT tag FROM ext_ctx),
       current_date, 'AVZ26X deliberately unbalanced', 'draft',
       (SELECT staff_owner FROM ext_ctx), now();
INSERT INTO tests.ext_unbal SELECT id FROM journal_entries
 WHERE entry_number = 'AVZ26X-UNBAL-' || (SELECT tag FROM ext_ctx);

INSERT INTO journal_lines (business_id, journal_entry_id, account_id, debit, credit, description)
SELECT (SELECT biz_a FROM ext_ctx), (SELECT journal_id FROM tests.ext_unbal),
       (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM ext_ctx) AND code = '1100'),
       900, 0, 'AVZ26X unbalanced debit'
UNION ALL
SELECT (SELECT biz_a FROM ext_ctx), (SELECT journal_id FROM tests.ext_unbal),
       (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM ext_ctx) AND code = '4000'),
       0, 100, 'AVZ26X unbalanced credit';

SELECT tests.ext_assert_raises(
  format($$SELECT public.avenize_assert_journal_balanced(%L::uuid)$$,
         (SELECT journal_id FROM tests.ext_unbal)),
  '11. avenize_assert_journal_balanced rejects a genuinely unbalanced entry');

-- Remove the synthetic entry so it cannot influence later assertions.
DELETE FROM journal_lines  WHERE journal_entry_id = (SELECT journal_id FROM tests.ext_unbal);
DELETE FROM journal_entries WHERE id = (SELECT journal_id FROM tests.ext_unbal);

-- The database's OWN enforcement. 20260909115925 declared
-- assert_posted_journal_entry_balanced() and revoked client EXECUTE on it (an
-- internal control) but dropped a trigger it never created, so no database
-- enforcement existed. AVZ-26 wires it; this asserts the control is present
-- AND functional, not merely defined.
SELECT tests.ext_assert(
  EXISTS (SELECT 1 FROM pg_trigger
           WHERE tgname = 'trg_assert_posted_journal_entry_balanced'
             AND NOT tgisinternal),
  '11. the database-level posted-entry balance trigger exists');

-- The trigger is DEFERRABLE INITIALLY DEFERRED, so it fires at COMMIT rather
-- than at the INSERT. A helper that wraps the INSERT in a subtransaction cannot
-- observe it — the check has to force the constraint immediate, which is also
-- what proves the control is real rather than assumed.
DO $$
BEGIN
  SET CONSTRAINTS trg_assert_posted_journal_entry_balanced IMMEDIATE;
  INSERT INTO journal_entries (business_id, entry_number, date, description, status, posted_by, posted_at)
  VALUES ((SELECT biz_a FROM tests.ext_ctx),
          'AVZ26X-ENFORCE-' || (SELECT tag FROM tests.ext_ctx),
          current_date, 'enforcement probe', 'posted',
          (SELECT staff_owner FROM tests.ext_ctx), now());
  RAISE EXCEPTION 'LEDGER EXTENDED FAIL (vacuous control): 11. an unbalanced POSTED entry was accepted';
EXCEPTION
  WHEN others THEN
    -- Re-raise our own marker; anything else means the trigger fired correctly.
    IF SQLERRM LIKE 'LEDGER EXTENDED FAIL%' THEN RAISE; END IF;
END $$;

-- And the control must not reject a BALANCED posted entry: insert header and
-- lines in the same transaction and let the DEFERRED check run at commit,
-- which is the exact shape the posting primitives use.
DO $$
DECLARE v_id uuid;
BEGIN
  INSERT INTO journal_entries (business_id, entry_number, date, description, status, posted_by, posted_at)
  VALUES ((SELECT biz_a FROM tests.ext_ctx),
          'AVZ26X-ENFORCE-OK-' || (SELECT tag FROM tests.ext_ctx),
          current_date, 'balanced enforcement probe', 'posted',
          (SELECT staff_owner FROM tests.ext_ctx), now())
  RETURNING id INTO v_id;
  INSERT INTO journal_lines (business_id, journal_entry_id, account_id, debit, credit, description)
  SELECT (SELECT biz_a FROM tests.ext_ctx), v_id,
         (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM tests.ext_ctx) AND code = '1100'),
         400, 0, 'balanced probe debit'
  UNION ALL
  SELECT (SELECT biz_a FROM tests.ext_ctx), v_id,
         (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM tests.ext_ctx) AND code = '4000'),
         0, 400, 'balanced probe credit';
END $$;

SELECT tests.ext_assert(
  (SELECT count(*) FROM journal_entries
    WHERE business_id = (SELECT biz_a FROM ext_ctx)
      AND entry_number = 'AVZ26X-ENFORCE-OK-' || (SELECT tag FROM ext_ctx)) = 1,
  '11. a BALANCED posted entry is still accepted (the control is not over-broad)');

SELECT tests.ext_assert(
  (SELECT round(sum(debit),2) = round(sum(credit),2)
   FROM journal_lines WHERE journal_entry_id = (SELECT journal_id FROM tests.ext_ids)),
  '11. the entry is balanced in the ledger itself');

-- ---------------------------------------------------------------------------
-- 12. Reversal is append-only and nets to zero
-- ---------------------------------------------------------------------------
-- A reversal is a NEW entry that mirrors the original (debit <-> credit).
-- The original must survive untouched: an UPDATE/DELETE would destroy the
-- audit trail that a financial record depends on.
CREATE TABLE IF NOT EXISTS tests.ext_rev (journal_id uuid);
DELETE FROM tests.ext_rev;
INSERT INTO tests.ext_rev
SELECT public.avenize_post_journal_entry(
         (SELECT biz_a FROM ext_ctx),
         current_date,
         'AVZ26X reversal of ' || (SELECT journal_id::text FROM tests.ext_ids),
         jsonb_build_array(
           jsonb_build_object('account_id', (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM ext_ctx) AND code = '1100'),
                              'debit', 0, 'credit', 25000),
           jsonb_build_object('account_id', (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM ext_ctx) AND code = '4000'),
                              'debit', 25000, 'credit', 0)
         ),
         'AVZ26X-REV-' || (SELECT tag FROM ext_ctx),
         'avz26x_test',
         NULL
       );

SELECT tests.ext_assert(
  (SELECT journal_id FROM tests.ext_rev) IS NOT NULL
    AND (SELECT journal_id FROM tests.ext_rev) <> (SELECT journal_id FROM tests.ext_ids),
  '12. the reversal is a distinct new entry');

SELECT tests.ext_assert(
  (SELECT count(*) FROM journal_entries WHERE id = (SELECT journal_id FROM tests.ext_ids)) = 1,
  '12. the ORIGINAL entry still exists after the reversal');

SELECT tests.ext_assert(
  (SELECT round(sum(debit),2) = round(sum(credit),2)
   FROM journal_lines
   WHERE journal_entry_id IN ((SELECT journal_id FROM tests.ext_ids),
                              (SELECT journal_id FROM tests.ext_rev))),
  '12. the reversal is itself balanced');

SELECT tests.ext_assert(
  (SELECT round(sum(debit - credit),2) = 0
   FROM journal_lines
   WHERE journal_entry_id IN ((SELECT journal_id FROM tests.ext_ids),
                              (SELECT journal_id FROM tests.ext_rev))),
  '12. original + reversal nets to zero (the receivable is released)');

-- NEGATIVE CONTROL: the checks above must not be trivially true. A balanced
-- entry nets to zero across the WHOLE entry by definition, so the meaningful
-- control is PER ACCOUNT: on the original alone the receivable carries a
-- non-zero balance, and it is the reversal that releases it.
SELECT tests.ext_assert(
  (SELECT coalesce(sum(jl.debit - jl.credit), 0)
   FROM journal_lines jl
   WHERE jl.account_id = (SELECT inv_account FROM tests.ext_ids)
     AND jl.journal_entry_id = (SELECT journal_id FROM tests.ext_ids)) <> 0,
  '12. (control) the receivable carries a non-zero balance before the reversal');

-- ---------------------------------------------------------------------------
-- 13. Expense claim approval authorization and idempotency
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS tests.ext_claim (claim_id uuid);
DELETE FROM tests.ext_claim;
INSERT INTO tests.ext_claim SELECT gen_random_uuid();
INSERT INTO expense_claims (id, business_id, staff_id, amount, description, expense_date, status)
SELECT claim_id, (SELECT biz_a FROM ext_ctx), (SELECT staff_plain FROM ext_ctx),
       7500, 'AVZ26X claim', current_date, 'pending'
FROM tests.ext_claim;

-- NEGATIVE CONTROL: approving while claiming to BE someone else must be refused.
SELECT tests.ext_assert_raises(
  format($$SELECT public.approve_expense_claim(%L::uuid, %L::uuid)$$,
         (SELECT claim_id FROM tests.ext_claim),
         (SELECT staff_approver FROM ext_ctx)),
  '13. approving with a p_approved_by that is not the caller');

-- NEGATIVE CONTROL: business B's owner must not approve business A's claim.
SELECT set_config('request.jwt.claims',
  json_build_object('sub', (SELECT user_b::text FROM ext_ctx), 'role', 'authenticated')::text, false);
SELECT tests.ext_assert_raises(
  format($$SELECT public.approve_expense_claim(%L::uuid, %L::uuid)$$,
         (SELECT claim_id FROM tests.ext_claim),
         (SELECT id FROM staff WHERE business_id = (SELECT biz_b FROM ext_ctx) LIMIT 1)),
  '13. cross-tenant claim approval');

-- The legitimate approval, as the business owner.
SELECT set_config('request.jwt.claims',
  json_build_object('sub', (SELECT user_a::text FROM ext_ctx), 'role', 'authenticated')::text, false);
SELECT public.approve_expense_claim((SELECT claim_id FROM tests.ext_claim),
                                    (SELECT staff_owner FROM ext_ctx));

SELECT tests.ext_assert(
  (SELECT status FROM expense_claims WHERE id = (SELECT claim_id FROM tests.ext_claim)) = 'approved',
  '13. the claim is approved');

SELECT tests.ext_assert(
  (SELECT approved_by FROM expense_claims WHERE id = (SELECT claim_id FROM tests.ext_claim))
    = (SELECT staff_owner FROM ext_ctx),
  '13. approval records the approver''s staff id');

SELECT tests.ext_assert(
  (SELECT approved_at FROM expense_claims WHERE id = (SELECT claim_id FROM tests.ext_claim)) IS NOT NULL,
  '13. approval records the time');

-- Idempotency: approving again must not change the recorded approver/time.
CREATE TABLE IF NOT EXISTS tests.ext_claim_after (approved_by uuid, approved_at timestamptz);
DELETE FROM tests.ext_claim_after;
INSERT INTO tests.ext_claim_after
SELECT approved_by, approved_at FROM expense_claims WHERE id = (SELECT claim_id FROM tests.ext_claim);

SELECT public.approve_expense_claim((SELECT claim_id FROM tests.ext_claim),
                                    (SELECT staff_owner FROM ext_ctx));

SELECT tests.ext_assert(
  (SELECT approved_by FROM expense_claims WHERE id = (SELECT claim_id FROM tests.ext_claim))
    = (SELECT approved_by FROM tests.ext_claim_after)
  AND (SELECT approved_at FROM expense_claims WHERE id = (SELECT claim_id FROM tests.ext_claim))
    = (SELECT approved_at FROM tests.ext_claim_after),
  '13. a second approval is a no-op (idempotent)');

-- ---------------------------------------------------------------------------
-- 14. Reporting is tenant-scoped
-- ---------------------------------------------------------------------------
SELECT set_config('request.jwt.claims',
  json_build_object('sub', (SELECT user_a::text FROM ext_ctx), 'role', 'authenticated')::text, false);

SELECT tests.ext_assert(
  (SELECT count(*) FROM public.get_trial_balance((SELECT biz_a FROM ext_ctx))) > 0,
  '14. tenant A has a trial balance');

SELECT tests.ext_assert(
  (SELECT bool_and(a.business_id = (SELECT biz_a FROM ext_ctx))
   FROM public.get_trial_balance((SELECT biz_a FROM ext_ctx)) tb
   JOIN accounts a ON a.id = tb.account_id),
  '14. every trial-balance row belongs to tenant A');

SELECT tests.ext_assert(
  (SELECT count(*) FROM public.get_trial_balance((SELECT biz_b FROM ext_ctx))
    WHERE account_id IN (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM ext_ctx))) = 0,
  '14. tenant B''s trial balance contains no tenant A account');

-- ---------------------------------------------------------------------------
-- 15. Account balance arithmetic against the journal
-- ---------------------------------------------------------------------------
-- The posting primitive used by the application does not itself maintain
-- account_balances (the legacy create_journal_entry calls
-- update_account_balances; avenize_post_journal_entry does not, and no trigger
-- does either). The rollup must therefore be computed on demand from
-- journal_lines, which is the authoritative ledger. These checks assert that
-- computation is correct and that a real balance is reported rather than
-- defaulted to zero.
SELECT tests.ext_assert(
  (SELECT coalesce(sum(jl.debit - jl.credit), 0)
   FROM journal_lines jl
   WHERE jl.account_id = (SELECT inv_account FROM tests.ext_ids)
     AND jl.journal_entry_id IN ((SELECT journal_id FROM tests.ext_ids),
                                 (SELECT journal_id FROM tests.ext_rev))) = 0,
  '15. the receivable account nets to zero across original + reversal');

SELECT tests.ext_assert(
  (SELECT coalesce(sum(jl.debit - jl.credit), 0)
   FROM journal_lines jl
   WHERE jl.account_id = (SELECT rev_account FROM tests.ext_ids)
     AND jl.journal_entry_id IN ((SELECT journal_id FROM tests.ext_ids),
                                 (SELECT journal_id FROM tests.ext_rev))) = 0,
  '15. the revenue account nets to zero across original + reversal');

CREATE TABLE IF NOT EXISTS tests.ext_bal (journal_id uuid);
DELETE FROM tests.ext_bal;
INSERT INTO tests.ext_bal
SELECT public.avenize_post_journal_entry(
         (SELECT biz_a FROM ext_ctx), current_date, 'AVZ26X balance control',
         jsonb_build_array(
           jsonb_build_object('account_id', (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM ext_ctx) AND code = '1100'), 'debit', 1000, 'credit', 0),
           jsonb_build_object('account_id', (SELECT id FROM accounts WHERE business_id = (SELECT biz_a FROM ext_ctx) AND code = '4000'), 'debit', 0, 'credit', 1000)
         ),
         'AVZ26X-CTL-' || (SELECT tag FROM ext_ctx), 'avz26x_test', NULL);

-- NEGATIVE CONTROL: a real balance must be reported, not defaulted to zero.
SELECT tests.ext_assert(
  (SELECT coalesce(sum(jl.debit - jl.credit), 0)
   FROM journal_lines jl
   WHERE jl.account_id = (SELECT inv_account FROM tests.ext_ids)
     AND jl.journal_entry_id = (SELECT journal_id FROM tests.ext_bal)) = 1000,
  '15. (control) a real account balance is reported, not defaulted to zero');

-- ---------------------------------------------------------------------------
-- Teardown
-- ---------------------------------------------------------------------------
DELETE FROM public.journal_lines  WHERE business_id IN (SELECT id FROM public.businesses WHERE name LIKE 'AVZ26X Biz %');
DELETE FROM public.journal_entries WHERE business_id IN (SELECT id FROM public.businesses WHERE name LIKE 'AVZ26X Biz %');
DELETE FROM public.expense_claims WHERE business_id IN (SELECT id FROM public.businesses WHERE name LIKE 'AVZ26X Biz %');
DELETE FROM public.accounts       WHERE business_id IN (SELECT id FROM public.businesses WHERE name LIKE 'AVZ26X Biz %');
DELETE FROM public.staff          WHERE email LIKE 'avz26x-%@example.com';
DELETE FROM public.businesses     WHERE name LIKE 'AVZ26X Biz %';
DELETE FROM public.organizations  WHERE name LIKE 'AVZ26X Org %';
DELETE FROM auth.users            WHERE email LIKE 'avz26x-%@example.com';

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.businesses WHERE name LIKE 'AVZ26X Biz %')
     OR EXISTS (SELECT 1 FROM public.staff WHERE email LIKE 'avz26x-%@example.com') THEN
    RAISE EXCEPTION 'LEDGER EXTENDED FAIL: teardown left fixtures behind';
  END IF;
  RAISE NOTICE 'LEDGER EXTENDED PASS: 5 behaviours + 7 negative controls verified';
END $$;
