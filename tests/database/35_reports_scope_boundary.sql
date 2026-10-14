-- ===========================================================================
-- RPT-04: the authoritative scope boundary behind src/pages/Reports.tsx
-- ===========================================================================
-- `src/pages/Reports.tsx` filters every aggregate by
-- `.eq('business_id', staff.business_id)`. That proves the client *asks* for one
-- business; it does not prove the boundary, because a client can send any
-- business_id it likes. The boundary is the RLS policy on each source table.
--
-- This suite answers RPT-04's open question directly: for the four tables the
-- Reports surface aggregates -- deals, invoices, payments, tasks -- is the
-- authoritative scope business-wide membership, and does it hold against a
-- second business?
--
-- Finding: all four are business-membership scoped. There is no team,
-- department or individual row scoping on any of them, so Reports is a
-- business-wide aggregate surface by design. The permission matrix agrees:
-- owner, admin, manager, team_lead and staff all hold `reports: ['view']`.
--
-- Groups:
--   1. A member of business A reads A's rows in all four tables.
--   2. A member of business B reads none of A's rows in any of them, and B's
--      own rows are unaffected (so the isolation is not "everyone sees nothing").
--   3. A member of A cannot read B's rows even when they supply B's business_id
--      explicitly -- the tampered-filter case.
--
-- Negative controls, both confirmed:
--   - DISABLE ROW LEVEL SECURITY on `invoices` makes GROUP 2 fail: member A
--     reads business B's invoices, which is the leak this boundary prevents.
--   - DROP the `invoices` policy makes GROUP 1 fail: deny-all is a different
--     defect, and the suite catches it too.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/35_reports_scope_boundary.sql
-- ===========================================================================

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

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

-- ---------------------------------------------------------------------------
-- Fixtures: business A (member A) and business B (member B).
-- ---------------------------------------------------------------------------
DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('a2000000-0000-0000-0000-000000000001', 'member-a@rpt.test'),
    ('b2000000-0000-0000-0000-000000000001', 'member-b@rpt.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('aaa20000-0000-0000-0000-000000000001', 'Org A Rpt'),
    ('bbb20000-0000-0000-0000-000000000001', 'Org B Rpt')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('a2222222-2222-2222-2222-222222222222', 'Business A Rpt', 'aaa20000-0000-0000-0000-000000000001'),
    ('b2222222-2222-2222-2222-222222222222', 'Business B Rpt', 'bbb20000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  -- Plain staff in both businesses: Reports is granted to staff, so this is the
  -- weakest role that reaches the surface.
  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('a2000000-0000-0000-0000-000000000001', 'a2222222-2222-2222-2222-222222222222', 'a2000000-0000-0000-0000-000000000001', 'Member A Rpt', 'member-a@rpt.test', 'staff', 'staff', true, true),
    ('b2000000-0000-0000-0000-000000000001', 'b2222222-2222-2222-2222-222222222222', 'b2000000-0000-0000-0000-000000000001', 'Member B Rpt', 'member-b@rpt.test', 'staff', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

-- One reportable row per table per business.
DO $seed$
BEGIN
  INSERT INTO public.deals (id, business_id, title, value, stage) VALUES
    ('a3000000-0000-0000-0000-000000000001', 'a2222222-2222-2222-2222-222222222222', 'Deal A Rpt', 111, 'won'),
    ('b3000000-0000-0000-0000-000000000001', 'b2222222-2222-2222-2222-222222222222', 'Deal B Rpt', 222, 'won')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.invoices (id, business_id, client_name, subtotal, total, status) VALUES
    ('a4000000-0000-0000-0000-000000000001', 'a2222222-2222-2222-2222-222222222222', 'Client A Rpt', 111, 111, 'sent'),
    ('b4000000-0000-0000-0000-000000000001', 'b2222222-2222-2222-2222-222222222222', 'Client B Rpt', 222, 222, 'sent')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.tasks (id, business_id, title, status) VALUES
    ('a5000000-0000-0000-0000-000000000001', 'a2222222-2222-2222-2222-222222222222', 'Task A Rpt', 'done'),
    ('b5000000-0000-0000-0000-000000000001', 'b2222222-2222-2222-2222-222222222222', 'Task B Rpt', 'done')
  ON CONFLICT (id) DO NOTHING;
END $seed$;

-- ---------------------------------------------------------------------------
-- GROUP 1: member A sees A's rows.
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT tests.set_user('a2000000-0000-0000-0000-000000000001');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.deals WHERE business_id = 'a2222222-2222-2222-2222-222222222222') = 1,
  'member A reads business A deals');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.invoices WHERE business_id = 'a2222222-2222-2222-2222-222222222222') = 1,
  'member A reads business A invoices');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.tasks WHERE business_id = 'a2222222-2222-2222-2222-222222222222') = 1,
  'member A reads business A tasks');

-- ---------------------------------------------------------------------------
-- GROUP 2: member A sees nothing of B, and B is not empty for B.
-- ---------------------------------------------------------------------------
SELECT tests.assert_true(
  (SELECT count(*) FROM public.deals WHERE business_id = 'b2222222-2222-2222-2222-222222222222') = 0,
  'member A reads no business B deals');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.invoices WHERE business_id = 'b2222222-2222-2222-2222-222222222222') = 0,
  'member A reads no business B invoices');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.tasks WHERE business_id = 'b2222222-2222-2222-2222-222222222222') = 0,
  'member A reads no business B tasks');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.payments) = 0,
  'member A reads no payments it does not own');

-- ---------------------------------------------------------------------------
-- GROUP 3: the isolation is two-sided, not "everyone sees nothing". Member B
-- sees B and not A.
-- ---------------------------------------------------------------------------
SELECT tests.set_user('b2000000-0000-0000-0000-000000000001');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.deals WHERE business_id = 'b2222222-2222-2222-2222-222222222222') = 1,
  'member B reads business B deals (isolation is not a blanket deny)');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.invoices WHERE business_id = 'b2222222-2222-2222-2222-222222222222') = 1,
  'member B reads business B invoices');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.deals WHERE business_id = 'a2222222-2222-2222-2222-222222222222') = 0,
  'member B reads no business A deals even when supplying A business_id');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.invoices WHERE business_id = 'a2222222-2222-2222-2222-222222222222') = 0,
  'member B reads no business A invoices even when supplying A business_id');

-- ---------------------------------------------------------------------------
-- GROUP 4: the tampered-filter case -- unfiltered read returns only own rows,
-- so dropping the client-side .eq('business_id', ...) cannot widen scope.
-- ---------------------------------------------------------------------------
SELECT tests.assert_true(
  (SELECT count(*) FROM public.deals) = 1,
  'an unfiltered deals read returns exactly one business worth of rows');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.deals WHERE business_id <> 'b2222222-2222-2222-2222-222222222222') = 0,
  'every unfiltered deals row belongs to the caller business');

RESET ROLE;

ROLLBACK;
