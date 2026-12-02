-- P1 regression: the tickets table must not be a lifecycle bypass.
--
-- Run after 20261202190000_support_tickets_lifecycle_lockdown.sql.
-- Proves, as a real client:
--   1. a direct status update is refused (42501) - support_case_transition owns it
--   2. a satisfaction_rating update still succeeds - the one permitted column
--   3. a forged terminal insert is refused - a client may only open a case
--   4. an ordinary open insert still succeeds
--   5. another business's tickets stay invisible

BEGIN;

DO $fixture$
BEGIN
  INSERT INTO public.organizations (id, name)
  VALUES ('fa000000-0000-7000-8000-000000000001', 'Support Lockdown Org') ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('fa000000-0000-7000-8000-000000000002','Support A','fa000000-0000-7000-8000-000000000001'),
    ('fa000000-0000-7000-8000-000000000003','Support B','fa000000-0000-7000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO auth.users (id, email) VALUES
    ('fa000000-0000-7000-8000-000000000004','support-actor@probe.test'),
    ('fa000000-0000-7000-8000-000000000005','support-foreign@probe.test')
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active) VALUES
    ('fa000000-0000-7000-8000-000000000006','fa000000-0000-7000-8000-000000000002','fa000000-0000-7000-8000-000000000004','Actor','Support Actor','support-actor@probe.test','owner','owner',true,true),
    ('fa000000-0000-7000-8000-000000000007','fa000000-0000-7000-8000-000000000003','fa000000-0000-7000-8000-000000000005','Foreign','Support Foreign','support-foreign@probe.test','owner','owner',true,true)
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.tickets (id, business_id, subject, status, priority) VALUES
    ('fa000000-0000-7000-8000-000000000008','fa000000-0000-7000-8000-000000000002','Existing case','open','medium'),
    ('fa000000-0000-7000-8000-000000000009','fa000000-0000-7000-8000-000000000003','Foreign case','open','medium')
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

SET LOCAL ROLE authenticated;
DO $t$
BEGIN
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub','fa000000-0000-7000-8000-000000000004','role','authenticated')::text, false);

  -- 1. lifecycle update refused
  BEGIN
    UPDATE public.tickets SET status = 'resolved'
     WHERE id = 'fa000000-0000-7000-8000-000000000008';
    RAISE EXCEPTION 'TEST FAIL: a client changed ticket status directly';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- 2. satisfaction_rating allowed
  UPDATE public.tickets SET satisfaction_rating = 5
   WHERE id = 'fa000000-0000-7000-8000-000000000008';

  -- 3. forged terminal insert refused
  BEGIN
    INSERT INTO public.tickets (id, business_id, subject, status, priority)
    VALUES ('fa000000-0000-7000-8000-00000000000a','fa000000-0000-7000-8000-000000000002',
            'Forged resolved','resolved','high');
    RAISE EXCEPTION 'TEST FAIL: a client forged a terminal ticket';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- 4. ordinary open insert still works
  INSERT INTO public.tickets (id, business_id, subject, status, priority)
  VALUES ('fa000000-0000-7000-8000-00000000000b','fa000000-0000-7000-8000-000000000002',
          'Legitimate new case','open','high');

  -- 6. forged lifecycle timestamps are refused
  BEGIN
    INSERT INTO public.tickets (id, business_id, subject, status, priority, resolved_at)
    VALUES ('fa000000-0000-7000-8000-00000000000c','fa000000-0000-7000-8000-000000000002',
            'Forged resolved_at','open','high', now());
    RAISE EXCEPTION 'TEST FAIL: a client forged resolved_at on insert';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  BEGIN
    INSERT INTO public.tickets (id, business_id, subject, status, priority, first_response_at)
    VALUES ('fa000000-0000-7000-8000-00000000000d','fa000000-0000-7000-8000-000000000002',
            'Forged first_response_at','open','high', now());
    RAISE EXCEPTION 'TEST FAIL: a client forged first_response_at on insert';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- 5. tenant isolation holds
  IF EXISTS (SELECT 1 FROM public.tickets WHERE id = 'fa000000-0000-7000-8000-000000000009') THEN
    RAISE EXCEPTION 'TEST FAIL: foreign business ticket visible';
  END IF;
END $t$;

RESET ROLE;

DO $verify$
DECLARE v_rating int; v_status text;
BEGIN
  SELECT satisfaction_rating, status INTO v_rating, v_status
    FROM public.tickets WHERE id = 'fa000000-0000-7000-8000-000000000008';
  IF v_rating IS DISTINCT FROM 5 THEN
    RAISE EXCEPTION 'TEST FAIL: satisfaction_rating was not persisted (%)', v_rating;
  END IF;
  IF v_status <> 'open' THEN
    RAISE EXCEPTION 'TEST FAIL: status changed to % despite the column grant', v_status;
  END IF;
END $verify$;

DO $done$ BEGIN RAISE NOTICE '56_support_tickets_lifecycle: ALL CHECKS PASSED'; END $done$;
ROLLBACK;
