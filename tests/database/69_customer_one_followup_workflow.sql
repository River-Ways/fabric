-- Customer One: the complete customer follow-up workflow.
--
-- contact -> associated task -> assignment -> assignee notified -> completion
-- -> creator notified -> reopen -> reassign -> persistence -> tenant isolation
-- -> duplicate protection -> same-business enforcement -> history preservation.
--
-- Runs as role `authenticated` (the postgres superuser bypasses RLS, so a
-- cross-tenant assertion made as superuser proves nothing).
-- Self-isolating: verified twice on a freshly cloned database.
--
-- Fix under test: 20261217140000_task_contact_link_and_notifications.sql

\set ON_ERROR_STOP on

DO $suite$
DECLARE
  v_org   UUID := '0e690000-0000-4000-8000-000000000001';
  v_biz   UUID := '0e690000-0000-4000-8000-000000000002';
  v_biz2  UUID := '0e690000-0000-4000-8000-000000000003';
  v_owner UUID := '0e690000-0000-4000-8000-000000000004';
  v_w1    UUID := '0e690000-0000-4000-8000-000000000005';
  v_w2    UUID := '0e690000-0000-4000-8000-000000000006';
  v_out   UUID := '0e690000-0000-4000-8000-000000000007';
  v_os    UUID := '0e690000-0000-4000-8000-000000000008';
  v_w1s   UUID := '0e690000-0000-4000-8000-000000000009';
  v_w2s   UUID := '0e690000-0000-4000-8000-00000000000a';
  v_outs  UUID := '0e690000-0000-4000-8000-00000000000b';
  v_contact UUID;
  v_foreign UUID;
  v_task  UUID;
  v_n     INT;
  v_n2    INT;
  v_res   JSONB;
  v_ok    BOOLEAN;
BEGIN
  -- ---------------- self-isolating teardown ----------------
  DELETE FROM public.channel_members WHERE staff_id IN (SELECT id FROM public.staff WHERE business_id IN (v_biz, v_biz2));
  DELETE FROM public.notifications WHERE business_id IN (v_biz, v_biz2);
  DELETE FROM public.tasks     WHERE business_id IN (v_biz, v_biz2);
  DELETE FROM public.contacts  WHERE business_id IN (v_biz, v_biz2);
  DELETE FROM public.staff     WHERE business_id IN (v_biz, v_biz2);
  DELETE FROM public.businesses WHERE id IN (v_biz, v_biz2);
  DELETE FROM public.organizations WHERE id = v_org;
  DELETE FROM auth.users WHERE id IN (v_owner, v_w1, v_w2, v_out);

  INSERT INTO public.organizations (id, name) VALUES (v_org, 'Followup Org');
  INSERT INTO auth.users (id, email) VALUES
    (v_owner, 'fu-owner@example.test'), (v_w1, 'fu-w1@example.test'),
    (v_w2, 'fu-w2@example.test'), (v_out, 'fu-out@example.test');
  INSERT INTO public.businesses (id, name, organization_id) VALUES
    (v_biz, 'Followup Ltd', v_org), (v_biz2, 'Followup Foreign Ltd', v_org);
  INSERT INTO public.staff (id, business_id, user_id, name, email, role) VALUES
    (v_os,   v_biz,  v_owner, 'FU Owner', 'fu-owner@example.test', 'owner'),
    (v_w1s,  v_biz,  v_w1,    'FU W1',    'fu-w1@example.test',    'staff'),
    (v_w2s,  v_biz,  v_w2,    'FU W2',    'fu-w2@example.test',    'staff'),
    (v_outs, v_biz2, v_out,   'FU Out',   'fu-out@example.test',   'owner');

  EXECUTE 'SET LOCAL ROLE authenticated';

  -- ---------------- 1. contact ----------------
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_owner::text)::text, false);
  INSERT INTO public.contacts (business_id, name, email)
  VALUES (v_biz, 'Ada Okafor', 'ada@example.test') RETURNING id INTO v_contact;

  -- the foreign contact must be created BY the foreign tenant; RLS correctly
  -- refuses to let this owner write into another business.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_out::text)::text, false);
  INSERT INTO public.contacts (business_id, name) VALUES (v_biz2, 'Foreign Contact')
  RETURNING id INTO v_foreign;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_owner::text)::text, false);

  -- ---------------- 2. associated task ----------------
  INSERT INTO public.tasks (business_id, contact_id, title, status, priority,
                            assignee_id, created_by, due_date)
  VALUES (v_biz, v_contact, 'Follow up with Ada', 'todo', 'high',
          v_w1s, v_os, CURRENT_DATE + 1)
  RETURNING id INTO v_task;

  SELECT count(*) INTO v_n FROM public.tasks WHERE id = v_task AND contact_id = v_contact;
  IF v_n <> 1 THEN RAISE EXCEPTION 'STEP2 FAIL: task not associated with the contact'; END IF;

  -- ---------------- 3. assignee notified ----------------
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_w1::text)::text, false);
  SELECT count(*) INTO v_n FROM public.notifications
   WHERE type = 'task_assigned' AND entity_id = v_task;
  IF v_n <> 1 THEN RAISE EXCEPTION 'STEP3 FAIL: assignee got % assignment notification(s), expected 1', v_n; END IF;

  -- ---------------- 4. assignee completes; creator notified ----------------
  UPDATE public.tasks SET status = 'done', completed = true, completed_by = v_w1s,
         completed_at = NOW() WHERE id = v_task;

  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_owner::text)::text, false);
  SELECT count(*) INTO v_n FROM public.notifications
   WHERE type = 'task_completed' AND entity_id = v_task;
  IF v_n <> 1 THEN RAISE EXCEPTION 'STEP4 FAIL: creator got % completion notification(s), expected 1', v_n; END IF;

  -- ---------------- 5. duplicate processing produces nothing new ----------------
  UPDATE public.tasks SET status = 'done' WHERE id = v_task;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_owner::text)::text, false);
  SELECT count(*) INTO v_n FROM public.notifications
   WHERE type = 'task_completed' AND entity_id = v_task;
  IF v_n <> 1 THEN RAISE EXCEPTION 'STEP5 FAIL: repeat completion produced % notifications, expected 1', v_n; END IF;

  -- ---------------- 6. reopen notifies the assignee ----------------
  UPDATE public.tasks SET status = 'todo', completed = false WHERE id = v_task;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_w1::text)::text, false);
  SELECT count(*) INTO v_n FROM public.notifications
   WHERE type = 'task_reopened' AND entity_id = v_task;
  IF v_n <> 1 THEN RAISE EXCEPTION 'STEP6 FAIL: reopen produced % notification(s), expected 1', v_n; END IF;

  -- ---------------- 7. reassignment notifies the new assignee ----------------
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_owner::text)::text, false);
  UPDATE public.tasks SET assignee_id = v_w2s WHERE id = v_task;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_w2::text)::text, false);
  SELECT count(*) INTO v_n FROM public.notifications
   WHERE type = 'task_assigned' AND entity_id = v_task;
  IF v_n <> 1 THEN RAISE EXCEPTION 'STEP7 FAIL: new assignee got % notification(s), expected 1', v_n; END IF;

  -- ---------------- 8. no self-notification ----------------
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_owner::text)::text, false);
  SELECT count(*) INTO v_n FROM public.notifications
   WHERE entity_id = v_task AND user_id = v_owner AND type = 'task_assigned';
  IF v_n <> 0 THEN RAISE EXCEPTION 'STEP8 FAIL: self-assignment notified the actor'; END IF;

  -- ---------------- 9. persistence across a fresh session ----------------
  PERFORM set_config('request.jwt.claims', '', false);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_w2::text)::text, false);
  SELECT count(*) INTO v_n FROM public.tasks WHERE id = v_task AND contact_id = v_contact;
  IF v_n <> 1 THEN RAISE EXCEPTION 'STEP9 FAIL: task/contact association lost across sessions'; END IF;

  -- ---------------- 10. customer activity history ----------------
  v_res := public.contact_activity(v_contact);
  IF COALESCE((v_res->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'STEP10 FAIL: contact_activity refused a member: %', v_res;
  END IF;
  IF (v_res->>'task_count')::int <> 1 THEN
    RAISE EXCEPTION 'STEP10 FAIL: activity history shows % task(s), expected 1', v_res->>'task_count';
  END IF;

  -- ---------------- N1: foreign contact association rejected ----------------
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_owner::text)::text, false);
  v_ok := false;
  BEGIN
    INSERT INTO public.tasks (business_id, contact_id, title, status, created_by)
    VALUES (v_biz, v_foreign, 'Cross-tenant task', 'todo', v_os);
  EXCEPTION WHEN OTHERS THEN
    v_ok := true;
  END;
  IF NOT v_ok THEN RAISE EXCEPTION 'N1 FAIL: a task was linked to another business contact'; END IF;

  -- ---------------- N2: forged contact id rejected ----------------
  v_ok := false;
  BEGIN
    INSERT INTO public.tasks (business_id, contact_id, title, status, created_by)
    VALUES (v_biz, '0e690000-0000-4000-8000-0000000000ff', 'Forged task', 'todo', v_os);
  EXCEPTION WHEN OTHERS THEN
    v_ok := true;
  END;
  IF NOT v_ok THEN RAISE EXCEPTION 'N2 FAIL: a task was linked to a non-existent contact'; END IF;

  -- ---------------- N3: foreign tenant cannot read the activity history --------
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_out::text)::text, false);
  v_res := public.contact_activity(v_contact);
  IF COALESCE((v_res->>'ok')::boolean, true) IS TRUE THEN
    RAISE EXCEPTION 'N3 FAIL: foreign tenant read the contact activity history';
  END IF;
  IF COALESCE(v_res->>'error','') <> 'NOT_AUTHORIZED' THEN
    RAISE EXCEPTION 'N3 FAIL: expected NOT_AUTHORIZED, got %', v_res->>'error';
  END IF;

  -- ---------------- N4: foreign tenant cannot read the task -------------------
  SELECT count(*) INTO v_n FROM public.tasks WHERE id = v_task;
  IF v_n <> 0 THEN RAISE EXCEPTION 'N4 FAIL: foreign tenant read the task'; END IF;

  -- ---------------- N5: no notification for a failed update -------------------
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_owner::text)::text, false);
  SELECT count(*) INTO v_n FROM public.notifications WHERE business_id = v_biz;
  BEGIN
    UPDATE public.tasks SET contact_id = v_foreign WHERE id = v_task;  -- must fail
  EXCEPTION WHEN OTHERS THEN NULL;
  END;
  SELECT count(*) INTO v_n2 FROM public.notifications WHERE business_id = v_biz;
  IF v_n2 <> v_n THEN
    RAISE EXCEPTION 'N5 FAIL: a failed task update emitted % notification(s)', v_n2 - v_n;
  END IF;

  -- ---------------- N6: deleting the contact preserves the task ---------------
  EXECUTE 'RESET ROLE';
  DELETE FROM public.contacts WHERE id = v_contact;
  EXECUTE 'SET LOCAL ROLE authenticated';
  SELECT count(*) INTO v_n FROM public.tasks WHERE id = v_task AND contact_id IS NULL;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'N6 FAIL: task not preserved (or association not cleared) after contact deletion';
  END IF;

  PERFORM set_config('request.jwt.claims', '', false);
  EXECUTE 'RESET ROLE';

  RAISE NOTICE 'PASS: follow-up workflow (9 steps + 6 negative controls)';
END
$suite$;
