-- Customer One journey, step 10: first meaningful business activity.
--
-- contact -> task -> assignment -> assignee acts -> completion -> notification
-- -> persistence -> tenant isolation.
--
-- Executed against the full migration chain. Self-isolating and re-runnable.
--
-- KNOWN MODEL GAP: `tasks` has no contact_id, so a task cannot be associated
-- with a contact in the schema. The journey step "create a task associated with
-- that contact where supported" is therefore NOT SUPPORTED. This suite records
-- that as an observation rather than inventing a link.

\set ON_ERROR_STOP on

DO $suite$
DECLARE
  v_org     UUID := '0e670000-0000-4000-8000-000000000001';
  v_biz     UUID := '0e670000-0000-4000-8000-000000000002';
  v_biz2    UUID := '0e670000-0000-4000-8000-000000000003';
  v_owner   UUID := '0e670000-0000-4000-8000-000000000004';
  v_worker  UUID := '0e670000-0000-4000-8000-000000000005';
  v_outsd   UUID := '0e670000-0000-4000-8000-000000000006';
  v_own_s   UUID := '0e670000-0000-4000-8000-000000000007';
  v_wrk_s   UUID := '0e670000-0000-4000-8000-000000000008';
  v_out_s   UUID := '0e670000-0000-4000-8000-000000000009';
  v_contact UUID;
  v_task    UUID;
  v_n       INT;
  v_txt     TEXT;
  v_notified INT := 0;
BEGIN
  -- ---------- self-isolating teardown ----------
  DELETE FROM public.channel_members WHERE staff_id IN (SELECT id FROM public.staff WHERE business_id IN (v_biz, v_biz2));
  DELETE FROM public.notifications WHERE business_id IN (v_biz, v_biz2);
  DELETE FROM public.tasks     WHERE business_id IN (v_biz, v_biz2);
  DELETE FROM public.contacts  WHERE business_id IN (v_biz, v_biz2);
  DELETE FROM public.staff     WHERE business_id IN (v_biz, v_biz2);
  DELETE FROM public.businesses WHERE id IN (v_biz, v_biz2);
  DELETE FROM public.organizations WHERE id = v_org;
  DELETE FROM auth.users WHERE id IN (v_owner, v_worker, v_outsd);

  -- ---------- fixture ----------
  INSERT INTO public.organizations (id, name) VALUES (v_org, 'Step10 Org');
  INSERT INTO auth.users (id, email) VALUES
    (v_owner, 'step10-owner@example.test'),
    (v_worker, 'step10-worker@example.test'),
    (v_outsd, 'step10-outsider@example.test');
  INSERT INTO public.businesses (id, name, organization_id) VALUES
    (v_biz,  'Step10 Ltd', v_org),
    (v_biz2, 'Step10 Foreign Ltd', v_org);
  INSERT INTO public.staff (id, business_id, user_id, name, email, role) VALUES
    (v_own_s, v_biz,  v_owner,  'Step10 Owner',   'step10-owner@example.test',  'owner'),
    (v_wrk_s, v_biz,  v_worker, 'Step10 Worker',  'step10-worker@example.test', 'staff'),
    (v_out_s, v_biz2, v_outsd,  'Step10 Foreign', 'step10-outsider@example.test','owner');

  -- Every assertion below must run as `authenticated`: the postgres superuser
  -- BYPASSES RLS, so a cross-tenant check performed as superuser proves nothing.
  EXECUTE 'SET LOCAL ROLE authenticated';

  -- =========================================================
  -- STEP 1 -- owner creates a contact
  -- =========================================================
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_owner::text)::text, false);
  INSERT INTO public.contacts (business_id, name, email)
  VALUES (v_biz, 'Ada Okafor', 'ada@example.test')
  RETURNING id INTO v_contact;

  -- STEP 2 -- the contact belongs to the owner's business
  SELECT business_id INTO v_txt FROM public.contacts WHERE id = v_contact;
  IF v_txt::UUID IS DISTINCT FROM v_biz THEN
    RAISE EXCEPTION 'STEP2 FAIL: contact in % not %', v_txt, v_biz;
  END IF;

  -- STEP 3 -- task. NOTE: no contact_id column exists, so no association is possible.
  INSERT INTO public.tasks (business_id, title, status, priority, assignee_id, created_by, due_date)
  VALUES (v_biz, 'Call Ada Okafor', 'todo', 'high', v_wrk_s, v_own_s, CURRENT_DATE + 2)
  RETURNING id INTO v_task;

  -- STEP 4/5 -- the assignee (a different user) can see the task
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_worker::text)::text, false);
  SELECT count(*) INTO v_n FROM public.tasks WHERE id = v_task;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'STEP5 FAIL: assignee cannot see their own task (% rows)', v_n;
  END IF;

  -- STEP 6 -- the assignee completes it
  UPDATE public.tasks SET status = 'done', completed = true, completed_by = v_wrk_s,
         completed_at = NOW()
   WHERE id = v_task;
  SELECT status INTO v_txt FROM public.tasks WHERE id = v_task;
  IF v_txt <> 'done' THEN
    RAISE EXCEPTION 'STEP6 FAIL: completion did not persist (status=%)', v_txt;
  END IF;

  -- STEP 7 -- notification generation + delivery-state observability
  SELECT count(*) INTO v_notified FROM public.notifications
   WHERE user_id = v_worker OR staff_id = v_wrk_s;
  RAISE NOTICE 'STEP7 notifications for assignee after assignment+completion: %', v_notified;
  SELECT count(*) INTO v_n FROM public.notifications
   WHERE (user_id = v_worker OR staff_id = v_wrk_s) AND sent = true;
  RAISE NOTICE 'STEP7 notifications marked sent=true: %', v_n;

  -- STEP 8 -- persistence across a fresh session (claims cleared then re-established)
  PERFORM set_config('request.jwt.claims', '', false);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_worker::text)::text, false);
  SELECT count(*) INTO v_n FROM public.tasks WHERE id = v_task AND status = 'done';
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'STEP8 FAIL: completed task did not survive a fresh session';
  END IF;

  -- =========================================================
  -- NEGATIVE CONTROLS
  -- =========================================================

  -- N1 -- a foreign tenant cannot read the contact
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_outsd::text)::text, false);
  SELECT count(*) INTO v_n FROM public.contacts WHERE id = v_contact;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'N1 FAIL: foreign tenant read the contact (% rows)', v_n;
  END IF;

  -- N2 -- a foreign tenant cannot read or complete the task
  SELECT count(*) INTO v_n FROM public.tasks WHERE id = v_task;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'N2 FAIL: foreign tenant read the task (% rows)', v_n;
  END IF;
  UPDATE public.tasks SET status = 'todo' WHERE id = v_task;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'N2 FAIL: foreign tenant modified the task (% rows)', v_n;
  END IF;

  -- N3 -- forged identifier: the outsider claims the owner's staff id in its claims
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_outsd::text, 'staff_id', v_own_s::text, 'business_id', v_biz::text)::text, false);
  SELECT count(*) INTO v_n FROM public.tasks WHERE id = v_task;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'N3 FAIL: forged staff_id/business_id claims granted access (% rows)', v_n;
  END IF;

  PERFORM set_config('request.jwt.claims', '', false);
  EXECUTE 'RESET ROLE';
  RAISE NOTICE 'PASS: step10 first activity + 3 tenant negative controls (contact, task, forged claims)';
END
$suite$;
