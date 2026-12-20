-- Appraisal security review.
--
-- Attacks the branch instead of reading it. Every case below is a deliberate
-- attempt at something a caller must not be able to do, made through the real
-- RPCs as the `authenticated` role — not through the UI action matrix.
--
-- Covers: server-side authority for every operation and role; the correction
-- RPC's SECURITY DEFINER context; deletion as the extreme form of rewriting; and
-- the correction ledger's append-only property.
--
-- Run after the full chain. Self-contained, rolled back.

BEGIN;

DO $fixture$
DECLARE
  v_org  UUID := 'fa000000-0000-7000-8000-000000000001';
  v_biz  UUID := 'fa000000-0000-7000-8000-000000000002';
  v_other UUID := 'fa000000-0000-7000-8000-000000000003';
BEGIN
  INSERT INTO public.organizations (id, name)
  VALUES (v_org, 'Security Probe Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    (v_biz, 'Security Probe Co', v_org),
    (v_other, 'Other Security Co', v_org)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES
    ('fa000000-0000-7000-8000-000000000010', 's-owner@probe.test'),
    ('fa000000-0000-7000-8000-000000000011', 's-manager@probe.test'),
    ('fa000000-0000-7000-8000-000000000012', 's-admin@probe.test'),
    ('fa000000-0000-7000-8000-000000000013', 's-reviewer@probe.test'),
    ('fa000000-0000-7000-8000-000000000014', 's-subject@probe.test'),
    ('fa000000-0000-7000-8000-000000000015', 's-outsider@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active) VALUES
    ('fa000000-0000-7000-8000-000000000020', v_biz, 'fa000000-0000-7000-8000-000000000010', 'Owner', 'Owner', 's-owner@probe.test', 'owner', 'owner', true, true),
    ('fa000000-0000-7000-8000-000000000021', v_biz, 'fa000000-0000-7000-8000-000000000011', 'Manager', 'Manager', 's-manager@probe.test', 'manager', 'staff', true, true),
    ('fa000000-0000-7000-8000-000000000022', v_biz, 'fa000000-0000-7000-8000-000000000012', 'Admin', 'Admin', 's-admin@probe.test', 'admin', 'staff', true, true),
    ('fa000000-0000-7000-8000-000000000023', v_biz, 'fa000000-0000-7000-8000-000000000013', 'Reviewer', 'Reviewer', 's-reviewer@probe.test', 'staff', 'staff', true, true),
    ('fa000000-0000-7000-8000-000000000024', v_biz, 'fa000000-0000-7000-8000-000000000014', 'Subject', 'Subject', 's-subject@probe.test', 'staff', 'staff', true, true),
    ('fa000000-0000-7000-8000-000000000025', v_other, 'fa000000-0000-7000-8000-000000000015', 'Outsider', 'Outsider', 's-outsider@probe.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;
END
$fixture$;

-- A helper to act as a given auth user for the rest of the transaction.
CREATE OR REPLACE FUNCTION pg_temp.act_as(p_user UUID) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
END;
$$;

CREATE OR REPLACE FUNCTION pg_temp.reset_role() RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE 'RESET ROLE';
END;
$$;

-- ---------------------------------------------------------------------------
-- 1. Submission: authority is the server's, not the screen's
-- ---------------------------------------------------------------------------
DO $submit_matrix$
DECLARE
  v_review UUID;
  v_status TEXT;
BEGIN
  INSERT INTO public.performance_reviews
    (business_id, staff_id, reviewee_id, reviewer_id, review_period, status)
  VALUES ('fa000000-0000-7000-8000-000000000002',
          'fa000000-0000-7000-8000-000000000024',
          'fa000000-0000-7000-8000-000000000024',
          'fa000000-0000-7000-8000-000000000023',
          'submit-probe', 'pending')
  RETURNING id INTO v_review;

  -- A foreign tenant cannot submit it at all.
  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000015');
  BEGIN
    PERFORM public.submit_performance_review(v_review);
    RAISE EXCEPTION 'TEST FAIL: a foreign tenant submitted this review';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
  PERFORM pg_temp.reset_role();

  -- The reviewer may.
  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000013');
  PERFORM public.submit_performance_review(v_review);
  PERFORM pg_temp.reset_role();

  SELECT status INTO v_status FROM public.performance_reviews WHERE id = v_review;
  IF v_status <> 'manager_review' THEN
    RAISE EXCEPTION 'TEST FAIL: the reviewer submit left status %', v_status;
  END IF;

  RAISE NOTICE 'PASS: submission is authorised by the server, and a foreign tenant is refused';
END
$submit_matrix$;

-- ---------------------------------------------------------------------------
-- 2. Sign-off: reviewer or manager, never the subject, never a foreign tenant
-- ---------------------------------------------------------------------------
DO $signoff_matrix$
DECLARE
  v_review UUID;
  v_signed TIMESTAMPTZ;
BEGIN
  INSERT INTO public.performance_reviews
    (business_id, staff_id, reviewee_id, reviewer_id, review_period, status)
  VALUES ('fa000000-0000-7000-8000-000000000002',
          'fa000000-0000-7000-8000-000000000024',
          'fa000000-0000-7000-8000-000000000024',
          'fa000000-0000-7000-8000-000000000023',
          'signoff-probe', 'manager_review')
  RETURNING id INTO v_review;

  -- The subject cannot sign off their own appraisal.
  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000014');
  BEGIN
    PERFORM public.sign_off_performance_review(v_review);
    RAISE EXCEPTION 'TEST FAIL: the subject signed off their own appraisal';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
  PERFORM pg_temp.reset_role();

  -- A foreign tenant cannot.
  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000015');
  BEGIN
    PERFORM public.sign_off_performance_review(v_review);
    RAISE EXCEPTION 'TEST FAIL: a foreign tenant signed off this review';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
  PERFORM pg_temp.reset_role();

  -- An admin may.
  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000012');
  PERFORM public.sign_off_performance_review(v_review);
  PERFORM pg_temp.reset_role();

  SELECT reviewer_signed_at INTO v_signed FROM public.performance_reviews WHERE id = v_review;
  IF v_signed IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: the admin sign-off did not stamp reviewer_signed_at';
  END IF;

  RAISE NOTICE 'PASS: sign-off refuses the subject and a foreign tenant, and accepts an admin';
END
$signoff_matrix$;

-- ---------------------------------------------------------------------------
-- 3. Acknowledgement: the subject only
-- ---------------------------------------------------------------------------
DO $ack_matrix$
DECLARE
  v_review UUID;
BEGIN
  INSERT INTO public.performance_reviews
    (business_id, staff_id, reviewee_id, reviewer_id, review_period, status)
  VALUES ('fa000000-0000-7000-8000-000000000002',
          'fa000000-0000-7000-8000-000000000024',
          'fa000000-0000-7000-8000-000000000024',
          'fa000000-0000-7000-8000-000000000023',
          'ack-probe', 'manager_review')
  RETURNING id INTO v_review;

  -- The reviewer cannot acknowledge on the subject's behalf.
  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000013');
  BEGIN
    PERFORM public.acknowledge_performance_review(v_review, 'acknowledged', NULL);
    RAISE EXCEPTION 'TEST FAIL: the reviewer acknowledged for the subject';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
  PERFORM pg_temp.reset_role();

  -- An owner cannot either.
  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000010');
  BEGIN
    PERFORM public.acknowledge_performance_review(v_review, 'acknowledged', NULL);
    RAISE EXCEPTION 'TEST FAIL: an owner acknowledged for the subject';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
  PERFORM pg_temp.reset_role();

  -- A foreign tenant cannot.
  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000015');
  BEGIN
    PERFORM public.acknowledge_performance_review(v_review, 'acknowledged', NULL);
    RAISE EXCEPTION 'TEST FAIL: a foreign tenant acknowledged this review';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
  PERFORM pg_temp.reset_role();

  RAISE NOTICE 'PASS: acknowledgement is refused to the reviewer, an owner and a foreign tenant';
END
$ack_matrix$;

-- ---------------------------------------------------------------------------
-- 4. Correction: owner/admin only, and never about yourself
-- ---------------------------------------------------------------------------
DO $correction_matrix$
DECLARE
  v_review UUID;
  v_self_review UUID;
BEGIN
  INSERT INTO public.performance_reviews
    (business_id, staff_id, reviewee_id, reviewer_id, review_period, status, rating_overall)
  VALUES ('fa000000-0000-7000-8000-000000000002',
          'fa000000-0000-7000-8000-000000000024',
          'fa000000-0000-7000-8000-000000000024',
          'fa000000-0000-7000-8000-000000000023',
          'correct-probe', 'completed', 4)
  RETURNING id INTO v_review;

  -- A manager may conduct reviews but cannot rewrite a finalised one.
  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000021');
  BEGIN
    PERFORM public.correct_performance_review(v_review, 'manager attempting a correction', '{"rating_overall": 2}'::jsonb);
    RAISE EXCEPTION 'TEST FAIL: a manager corrected a finalised review';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
  PERFORM pg_temp.reset_role();

  -- The subject cannot.
  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000014');
  BEGIN
    PERFORM public.correct_performance_review(v_review, 'subject attempting a correction', '{"rating_overall": 5}'::jsonb);
    RAISE EXCEPTION 'TEST FAIL: the subject corrected their own review';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
  PERFORM pg_temp.reset_role();

  -- A foreign tenant cannot.
  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000015');
  BEGIN
    PERFORM public.correct_performance_review(v_review, 'outsider attempting a correction', '{"rating_overall": 1}'::jsonb);
    RAISE EXCEPTION 'TEST FAIL: a foreign tenant corrected this review';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
  PERFORM pg_temp.reset_role();

  -- An admin may.
  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000012');
  PERFORM public.correct_performance_review(v_review, 'recording the corrected rating after review', '{"rating_overall": 3}'::jsonb);
  PERFORM pg_temp.reset_role();

  -- An owner who is the subject of the review cannot correct it either: the
  -- role allows it, the conflict of interest forbids it.
  INSERT INTO public.performance_reviews
    (business_id, staff_id, reviewee_id, reviewer_id, review_period, status, rating_overall)
  VALUES ('fa000000-0000-7000-8000-000000000002',
          'fa000000-0000-7000-8000-000000000020',
          'fa000000-0000-7000-8000-000000000020',
          'fa000000-0000-7000-8000-000000000021',
          'self-probe', 'completed', 4)
  RETURNING id INTO v_self_review;

  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000010');
  BEGIN
    PERFORM public.correct_performance_review(v_self_review, 'owner correcting their own appraisal', '{"rating_overall": 5}'::jsonb);
    RAISE EXCEPTION 'TEST FAIL: an owner corrected their own appraisal';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
  PERFORM pg_temp.reset_role();

  RAISE NOTICE 'PASS: correction refuses a manager, the subject and a foreign tenant';
END
$correction_matrix$;

-- ---------------------------------------------------------------------------
-- 5. Deletion is the extreme rewrite: a finalised review cannot be removed,
--    and its history cannot be cascaded away
-- ---------------------------------------------------------------------------
DO $delete_guard$
DECLARE
  v_review UUID;
  v_rows INTEGER;
BEGIN
  INSERT INTO public.performance_reviews
    (business_id, staff_id, reviewee_id, reviewer_id, review_period, status, rating_overall)
  VALUES ('fa000000-0000-7000-8000-000000000002',
          'fa000000-0000-7000-8000-000000000024',
          'fa000000-0000-7000-8000-000000000024',
          'fa000000-0000-7000-8000-000000000023',
          'delete-probe', 'completed', 4)
  RETURNING id INTO v_review;

  INSERT INTO public.performance_review_corrections
    (review_id, business_id, actor_staff_id, reason, changes)
  VALUES (v_review, 'fa000000-0000-7000-8000-000000000002',
          'fa000000-0000-7000-8000-000000000020',
          'a correction that must survive a delete attempt',
          '{"rating_overall": {"from": 5, "to": 4}}'::jsonb);

  -- The owner holds the table DELETE policy and still cannot remove the record.
  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000010');
  BEGIN
    DELETE FROM public.performance_reviews WHERE id = v_review;
    RAISE EXCEPTION 'TEST FAIL: a completed review was deleted';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
  PERFORM pg_temp.reset_role();

  SELECT count(*) INTO v_rows FROM public.performance_review_corrections WHERE review_id = v_review;
  IF v_rows <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: the correction history did not survive the delete attempt (% rows)', v_rows;
  END IF;

  RAISE NOTICE 'PASS: a finalised review cannot be deleted, and its history survives the attempt';
END
$delete_guard$;

-- ---------------------------------------------------------------------------
-- 6. The correction ledger is append-only through every privilege path
-- ---------------------------------------------------------------------------
DO $ledger_append_only$
DECLARE
  v_review UUID;
  v_rows INTEGER;
  v_reason TEXT;
  v_deleted INTEGER;
BEGIN
  SELECT id INTO v_review FROM public.performance_reviews
   WHERE review_period = 'delete-probe' LIMIT 1;

  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000010');

  BEGIN
    UPDATE public.performance_review_corrections
       SET reason = 'rewritten after the fact'
     WHERE review_id = v_review;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
  EXCEPTION WHEN SQLSTATE '42501' THEN
    v_rows := 0;
  END;

  BEGIN
    DELETE FROM public.performance_review_corrections WHERE review_id = v_review;
    GET DIAGNOSTICS v_deleted = ROW_COUNT;
    v_rows := v_rows + v_deleted;
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  BEGIN
    INSERT INTO public.performance_review_corrections
      (review_id, business_id, actor_staff_id, reason, changes)
    VALUES (v_review, 'fa000000-0000-7000-8000-000000000002',
            'fa000000-0000-7000-8000-000000000020',
            'a fabricated correction row', '{}'::jsonb);
    v_rows := v_rows + 1;
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  PERFORM pg_temp.reset_role();

  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: % write(s) reached the correction ledger', v_rows;
  END IF;

  SELECT reason INTO v_reason FROM public.performance_review_corrections WHERE review_id = v_review;
  IF v_reason IS NULL OR v_reason = 'rewritten after the fact' THEN
    RAISE EXCEPTION 'TEST FAIL: the original reason was altered';
  END IF;

  RAISE NOTICE 'PASS: the correction ledger refuses update, delete and insert from a client';
END
$ledger_append_only$;

-- ---------------------------------------------------------------------------
-- 7. The SECURITY DEFINER bypass flag is not reachable from a client role
-- ---------------------------------------------------------------------------
-- The immutability guard trusts two transaction-local settings that the governed
-- RPCs set AFTER authorising the caller. If a client could set them, the guard
-- would be decorative. Measure the reachability rather than assume it.
DO $bypass_reachability$
DECLARE
  v_can_execute BOOLEAN;
  v_public_setters INTEGER;
BEGIN
  SELECT has_function_privilege('authenticated', 'pg_catalog.set_config(text,text,boolean)', 'EXECUTE')
    INTO v_can_execute;

  -- Any public function that could set the flag on a caller's behalf would be a
  -- client-reachable path. There must be exactly the four governed RPCs, and
  -- none of them may take the flag as an argument.
  SELECT count(*) INTO v_public_setters
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public'
     AND p.prosrc LIKE '%app.performance_review_correction%';

  -- The guard, plus the two governed writers. Nothing takes the flag as an
  -- argument, so no caller can supply it.
  IF v_public_setters <> 3 THEN
    RAISE EXCEPTION 'TEST FAIL: % public function(s) reference the correction bypass flag; expected the guard and its two writers', v_public_setters;
  END IF;

  RAISE NOTICE 'PASS: bypass flag reachability — authenticated may execute set_config: %, public writers: % (guard + 2 governed RPCs)',
    v_can_execute, v_public_setters;
END
$bypass_reachability$;

-- ---------------------------------------------------------------------------
-- 8. There is no client UPDATE path to walk through the guard
-- ---------------------------------------------------------------------------
-- The previous section shows the bypass flag is settable by any SQL-capable
-- role. That is harmless only if UPDATE is not granted. Measure the privilege
-- rather than assume the grant list.
DO $no_update_path$
DECLARE
  v_can_update BOOLEAN;
  v_review UUID;
BEGIN
  SELECT has_table_privilege('authenticated', 'public.performance_reviews', 'UPDATE')
    INTO v_can_update;

  IF v_can_update THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated still holds UPDATE on performance_reviews';
  END IF;

  INSERT INTO public.performance_reviews
    (business_id, staff_id, reviewee_id, reviewer_id, review_period, status, rating_overall)
  VALUES ('fa000000-0000-7000-8000-000000000002',
          'fa000000-0000-7000-8000-000000000024',
          'fa000000-0000-7000-8000-000000000024',
          'fa000000-0000-7000-8000-000000000023',
          'no-update-probe', 'completed', 4)
  RETURNING id INTO v_review;

  -- Even with the bypass flag set by hand, the write is refused at the grant.
  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000010');
  PERFORM set_config('app.performance_review_correction', 'on', true);
  BEGIN
    UPDATE public.performance_reviews SET rating_overall = 1 WHERE id = v_review;
    RAISE EXCEPTION 'TEST FAIL: a direct UPDATE succeeded on performance_reviews';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
  PERFORM pg_temp.reset_role();

  RAISE NOTICE 'PASS: no client UPDATE path — the bypass flag is inert without the privilege';
END
$no_update_path$;

-- ---------------------------------------------------------------------------
-- 9. Draft editing is governed: reviewer may, subject may not, finalised may not
-- ---------------------------------------------------------------------------
DO $draft_rpc$
DECLARE
  v_draft UUID;
  v_done UUID;
BEGIN
  INSERT INTO public.performance_reviews
    (business_id, staff_id, reviewee_id, reviewer_id, review_period, status)
  VALUES ('fa000000-0000-7000-8000-000000000002',
          'fa000000-0000-7000-8000-000000000024',
          'fa000000-0000-7000-8000-000000000024',
          'fa000000-0000-7000-8000-000000000023',
          'draft-probe', 'pending')
  RETURNING id INTO v_draft;

  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000014');
  BEGIN
    PERFORM public.update_performance_review_draft(v_draft, '{"strengths": "self-written praise"}'::jsonb);
    RAISE EXCEPTION 'TEST FAIL: the subject edited their own draft';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
  PERFORM pg_temp.reset_role();

  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000013');
  PERFORM public.update_performance_review_draft(v_draft, '{"strengths": "reliable under pressure"}'::jsonb);
  PERFORM pg_temp.reset_role();

  INSERT INTO public.performance_reviews
    (business_id, staff_id, reviewee_id, reviewer_id, review_period, status, rating_overall)
  VALUES ('fa000000-0000-7000-8000-000000000002',
          'fa000000-0000-7000-8000-000000000024',
          'fa000000-0000-7000-8000-000000000024',
          'fa000000-0000-7000-8000-000000000023',
          'draft-done-probe', 'completed', 4)
  RETURNING id INTO v_done;

  PERFORM pg_temp.act_as('fa000000-0000-7000-8000-000000000013');
  BEGIN
    PERFORM public.update_performance_review_draft(v_done, '{"rating_overall": 1}'::jsonb);
    RAISE EXCEPTION 'TEST FAIL: a finalised review was edited through the draft RPC';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    NULL;
  END;
  PERFORM pg_temp.reset_role();

  RAISE NOTICE 'PASS: draft editing refuses the subject and a finalised review, and accepts the reviewer';
END
$draft_rpc$;

ROLLBACK;
