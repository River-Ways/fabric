-- ============================================
-- Inactive-membership RLS closure (legacy inline membership policies)
-- ============================================
-- A deactivated staff row must not keep access to business records merely
-- because the row still exists. The canonical resolver get_current_staff()
-- fails closed on staff.active / staff.is_active; the oldest feature
-- migrations express membership inline as
--   business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid())
-- and never consult either flag.
--
-- zzzzzzzzzzzzzzzzzzzzzzzzz_inactive_membership_policy_closure.sql rewrites
-- the exact inline shapes. This suite proves the result behaviorally on one
-- sensitive table per domain (payroll, inventory, documents, legal,
-- procurement), and proves the active member of the same business keeps
-- access so the fix is not an over-restriction.
--
-- Run with: psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/45_inactive_membership_policy_closure.sql
-- ============================================

BEGIN;

-- Fixture. The on_business_created triggers provision channels/membership and
-- are irrelevant here; disable them so the fixture stays minimal.
DO $$
DECLARE r record;
BEGIN
  FOR r IN SELECT t.tgname
             FROM pg_trigger t
             JOIN pg_class c ON c.oid = t.tgrelid
             JOIN pg_namespace n ON n.oid = c.relnamespace
            WHERE n.nspname = 'public'
              AND c.relname = 'businesses'
              AND NOT t.tgisinternal
              AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I', r.tgname);
  END LOOP;
END $$;

INSERT INTO auth.users (id, email) VALUES
  ('66666666-6666-6666-6666-666666666661', 'owner-inactive-suite@biz.test'),
  ('66666666-6666-6666-6666-666666666662', 'gone-inactive-suite@biz.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name)
VALUES ('66600000-0000-0000-0000-000000000001', 'Org Inactive Suite')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id)
VALUES ('66660000-0000-0000-0000-000000000001', 'Biz Inactive Suite',
        '66600000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind) VALUES
  ('66680000-0000-0000-0000-000000000001', '66660000-0000-0000-0000-000000000001',
   '66666666-6666-6666-6666-666666666661', 'Owner Inactive Suite',
   'owner-inactive-suite@biz.test', 'owner', 'owner'),
  ('66680000-0000-0000-0000-000000000002', '66660000-0000-0000-0000-000000000001',
   '66666666-6666-6666-6666-666666666662', 'Gone Inactive Suite',
   'gone-inactive-suite@biz.test', 'staff', 'staff')
ON CONFLICT (id) DO NOTHING;

UPDATE public.staff
   SET active = false, is_active = false
 WHERE id = '66680000-0000-0000-0000-000000000002';

INSERT INTO public.payroll_runs (id, business_id, period_start, period_end)
VALUES ('66670000-0000-0000-0000-000000000001', '66660000-0000-0000-0000-000000000001',
        '2026-01-01', '2026-01-31');

INSERT INTO public.inventory (id, business_id, name)
VALUES ('66670000-0000-0000-0000-000000000002', '66660000-0000-0000-0000-000000000001',
        'Suite widget');

INSERT INTO public.documents (id, business_id, name, file_type, size_bytes, storage_path)
VALUES ('66670000-0000-0000-0000-000000000003', '66660000-0000-0000-0000-000000000001',
        'Suite contract.pdf', 'application/pdf', 10, 'suite/contract.pdf');

INSERT INTO public.legal_contracts (id, business_id, title)
VALUES ('66670000-0000-0000-0000-000000000004', '66660000-0000-0000-0000-000000000001',
        'Suite NDA');

INSERT INTO public.purchase_requests (id, business_id, title)
VALUES ('66670000-0000-0000-0000-000000000005', '66660000-0000-0000-0000-000000000001',
        'Suite laptops');

-- ---- deactivated member: no read, no write ----
SELECT set_config('request.jwt.claims',
  json_build_object('sub', '66666666-6666-6666-6666-666666666662', 'role', 'authenticated')::text,
  false);
SET LOCAL ROLE authenticated;

DO $$
DECLARE n integer; bad text := '';
BEGIN
  SELECT count(*) INTO n FROM public.payroll_runs;
  IF n <> 0 THEN bad := bad || ' payroll=' || n; END IF;
  SELECT count(*) INTO n FROM public.inventory;
  IF n <> 0 THEN bad := bad || ' inventory=' || n; END IF;
  SELECT count(*) INTO n FROM public.documents;
  IF n <> 0 THEN bad := bad || ' documents=' || n; END IF;
  SELECT count(*) INTO n FROM public.legal_contracts;
  IF n <> 0 THEN bad := bad || ' legal_contracts=' || n; END IF;
  SELECT count(*) INTO n FROM public.purchase_requests;
  IF n <> 0 THEN bad := bad || ' purchase_requests=' || n; END IF;

  UPDATE public.payroll_runs SET period_end = '2026-02-28';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 0 THEN bad := bad || ' payroll_rows_updated=' || n; END IF;

  IF bad <> '' THEN
    RAISE EXCEPTION 'FAIL - deactivated staff retained business access:%', bad;
  END IF;
  RAISE NOTICE 'PASS - deactivated staff reads and writes 0 rows in every sampled domain';
END $$;

RESET ROLE;

-- ---- active member of the same business: access is preserved ----
SELECT set_config('request.jwt.claims',
  json_build_object('sub', '66666666-6666-6666-6666-666666666661', 'role', 'authenticated')::text,
  false);
SET LOCAL ROLE authenticated;

DO $$
DECLARE n integer; bad text := '';
BEGIN
  SELECT count(*) INTO n FROM public.payroll_runs;
  IF n <> 1 THEN bad := bad || ' payroll=' || n; END IF;
  SELECT count(*) INTO n FROM public.inventory;
  IF n <> 1 THEN bad := bad || ' inventory=' || n; END IF;
  SELECT count(*) INTO n FROM public.documents;
  IF n <> 1 THEN bad := bad || ' documents=' || n; END IF;
  SELECT count(*) INTO n FROM public.legal_contracts;
  IF n <> 1 THEN bad := bad || ' legal_contracts=' || n; END IF;
  SELECT count(*) INTO n FROM public.purchase_requests;
  IF n <> 1 THEN bad := bad || ' purchase_requests=' || n; END IF;

  UPDATE public.payroll_runs SET period_end = '2026-02-28';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN bad := bad || ' payroll_rows_updated=' || n; END IF;

  IF bad <> '' THEN
    RAISE EXCEPTION 'FAIL - active member lost business access:%', bad;
  END IF;
  RAISE NOTICE 'PASS - active member keeps read and write access';
END $$;

RESET ROLE;

-- ---- catalog guard: the exact inline shapes must not return ----
-- The three billing tables are excluded because they are closed in
-- zzzzzzzzzzzzzzzzzzzzzzzzz_billing_read_active_membership.sql and asserted by
-- tests/database/04_rls_attack_suite.sql; both files land together.
DO $$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n
    FROM pg_policies
   WHERE schemaname = 'public'
     AND permissive = 'PERMISSIVE'
     AND cmd IN ('SELECT','ALL')
     AND tablename NOT IN ('business_subscriptions','subscription_payments','subscription_invoices')
     AND (qual = '(business_id IN ( SELECT staff.business_id FROM staff WHERE (staff.user_id = auth.uid())))'
          OR qual LIKE '(business_id IN ( SELECT staff.business_id FROM staff WHERE ((staff.user_id = auth.uid()) AND (staff.role = ANY (ARRAY%');
  IF n <> 0 THEN
    RAISE EXCEPTION 'FAIL - % legacy inline-membership policies remain', n;
  END IF;
  RAISE NOTICE 'PASS - no legacy inline-membership policy remains on tenant tables';
END $$;

ROLLBACK;
