-- Cross-module acceptance: the journeys a "one connected platform" claim needs.
--
-- WHY THIS EXISTS
-- Every defect fixed by 20261222170000_module_integration_closeout.sql was
-- invisible to typecheck, to the unit suite and to the object-level contract:
-- each object existed, each page compiled, and the modules still disagreed.
-- A module-level test cannot catch that. These journeys drive one module's real
-- operation and assert the row another module reads.
--
-- Each block fails loudly (raise exception) and prints OK when it passes.
-- Run with:
--   psql -v ON_ERROR_STOP=1 -f tests/database/34_module_integration_acceptance.sql
--
-- Fixtures are created per run (unique business + user), so the suite is
-- re-runnable. Teardown is avoided for the same reason as 09: audit triggers
-- write rows that reference the business being deleted.

\set ON_ERROR_STOP on

-- ---------------------------------------------------------------- fixtures
do $fix$
declare
  v_org uuid;
  v_biz uuid;
  v_other_org uuid;
  v_other_biz uuid;
  v_user uuid;
  v_other_user uuid;
  v_staff uuid;
  v_other_staff uuid;
  v_run text := substr(gen_random_uuid()::text, 1, 8);
begin
  insert into public.organizations (name) values ('modint-co-' || v_run) returning id into v_org;
  insert into public.businesses (name, organization_id)
  values ('modint-biz-' || v_run, v_org) returning id into v_biz;

  insert into public.organizations (name) values ('modint-other-' || v_run) returning id into v_other_org;
  insert into public.businesses (name, organization_id)
  values ('modint-other-biz-' || v_run, v_other_org) returning id into v_other_biz;

  insert into auth.users (id, email) values (gen_random_uuid(), 'modint-' || v_run || '@example.test')
  returning id into v_user;
  insert into public.staff (business_id, user_id, name, email, role)
  values (v_biz, v_user, 'Module Owner', 'modint-' || v_run || '@example.test', 'owner')
  returning id into v_staff;

  insert into auth.users (id, email) values (gen_random_uuid(), 'modint-other-' || v_run || '@example.test')
  returning id into v_other_user;
  insert into public.staff (business_id, user_id, name, email, role)
  values (v_other_biz, v_other_user, 'Other Owner', 'modint-other-' || v_run || '@example.test', 'owner')
  returning id into v_other_staff;

  perform set_config('modint.biz', v_biz::text, false);
  perform set_config('modint.other_biz', v_other_biz::text, false);
  perform set_config('modint.staff', v_staff::text, false);
  perform set_config('modint.user', v_user::text, false);
  perform set_config('modint.other_user', v_other_user::text, false);
end
$fix$;

-- ============================================================
-- J1. Projects -> canonical project record
-- The Projects board writes `jobs`. Everything else reads `projects`.
-- ============================================================
do $j1$
declare
  v_biz uuid := current_setting('modint.biz')::uuid;
  v_staff uuid := current_setting('modint.staff')::uuid;
  v_job uuid;
  v_project uuid;
  v_status text;
  v_name text;
begin
  insert into public.jobs (business_id, job_number, title, client_name, stage, end_date, staff_id)
  values (v_biz, 'JOB-J1', 'J1 Kitchen refit', 'Ada Client', 'enquiry', CURRENT_DATE + 30, v_staff)
  returning id, project_id into v_job, v_project;

  if v_project is null then
    raise exception 'J1: creating a job did not link a canonical project row';
  end if;

  select name, status into v_name, v_status from public.projects where id = v_project;
  if v_name is distinct from 'J1 Kitchen refit' then
    raise exception 'J1: project name is % (expected the job title)', v_name;
  end if;
  if v_status is distinct from 'active' then
    raise exception 'J1: enquiry job mapped to project status % (expected active)', v_status;
  end if;

  perform set_config('modint.job', v_job::text, false);
  perform set_config('modint.project', v_project::text, false);
  raise notice 'OK  J1 job insert creates and links the canonical project';
end
$j1$;

-- ============================================================
-- J2. Projects -> Dashboard / CapacityPlanning read surface
-- The Dashboard counts `projects` rows that are not finished.
-- ============================================================
do $j2$
declare
  v_biz uuid := current_setting('modint.biz')::uuid;
  v_active int;
begin
  -- Mirrors Dashboard.tsx activeProjects: a project counts as active unless its
  -- status is finished. 'done' is the canonical finished value; 'completed' is
  -- accepted too so a legacy row cannot inflate the count.
  select count(*) into v_active
    from public.projects
   where business_id = v_biz
     and status not in ('done', 'completed', 'cancelled');

  if v_active < 1 then
    raise exception 'J2: Dashboard would still show 0 active projects';
  end if;
  raise notice 'OK  J2 Projects rows reach the Dashboard read surface (%)', v_active;
end
$j2$;

-- ============================================================
-- J3. Projects stage vocabulary — every stage the board offers is storable
-- ============================================================
do $j3$
declare
  v_job uuid := current_setting('modint.job')::uuid;
  v_stage text;
  v_offered text[] := array['enquiry','quoted','approved','materials_allocated',
                            'in_progress','inspection','completed','invoiced','paid'];
begin
  foreach v_stage in array v_offered loop
    begin
      update public.jobs set stage = v_stage where id = v_job;
    exception when others then
      raise exception 'J3: the Projects board offers stage % but the schema rejects it: %',
        v_stage, sqlerrm;
    end;
  end loop;
  raise notice 'OK  J3 all 9 board stages are storable';
end
$j3$;

-- ============================================================
-- J4. Stage -> project lifecycle projection
-- ============================================================
do $j4$
declare
  v_job uuid := current_setting('modint.job')::uuid;
  v_project uuid := current_setting('modint.project')::uuid;
  v_status text;
begin
  update public.jobs set stage = 'paid' where id = v_job;
  select status into v_status from public.projects where id = v_project;
  if v_status is distinct from 'done' then
    raise exception 'J4: a paid job left the project at % (expected done)', v_status;
  end if;

  update public.jobs set stage = 'in_progress' where id = v_job;
  select status into v_status from public.projects where id = v_project;
  if v_status is distinct from 'active' then
    raise exception 'J4: an in-progress job left the project at % (expected active)', v_status;
  end if;

  update public.jobs set stage = 'cancelled' where id = v_job;
  select status into v_status from public.projects where id = v_project;
  if v_status is distinct from 'cancelled' then
    raise exception 'J4: a cancelled job left the project at % (expected cancelled)', v_status;
  end if;

  update public.jobs set stage = 'in_progress' where id = v_job;
  raise notice 'OK  J4 job stage projects onto the project lifecycle';
end
$j4$;

-- ============================================================
-- J5. Task -> Project link (the relationship the schema always had)
-- ============================================================
do $j5$
declare
  v_biz uuid := current_setting('modint.biz')::uuid;
  v_project uuid := current_setting('modint.project')::uuid;
  v_task uuid;
  v_linked int;
begin
  insert into public.tasks (business_id, project_id, title, status)
  values (v_biz, v_project, 'J5 install cabinets', 'todo')
  returning id into v_task;

  select count(*) into v_linked
    from public.tasks where project_id = v_project and id = v_task;
  if v_linked <> 1 then
    raise exception 'J5: task did not attach to the project';
  end if;
  perform set_config('modint.task', v_task::text, false);
  raise notice 'OK  J5 tasks attach to a project created by the Projects module';
end
$j5$;

-- ============================================================
-- J6. CRM -> Automations (deal_created)
-- A deal insert emits deal_created; an automation on that trigger must run and
-- create its task.
-- ============================================================
do $j6$
declare
  v_biz uuid := current_setting('modint.biz')::uuid;
  v_staff uuid := current_setting('modint.staff')::uuid;
  v_automation uuid;
  v_deal uuid;
  v_runs int;
  v_tasks int;
begin
  insert into public.automations
    (business_id, name, trigger_type, action_type, action_config, enabled, created_by)
  values (v_biz, 'J6 new deal -> task', 'deal_created', 'create_task',
          '{"title":"J6 follow up the new deal","priority":"high"}'::jsonb, true, v_staff)
  returning id into v_automation;

  insert into public.deals (business_id, title, value, stage, owner_id)
  values (v_biz, 'J6 Deal', 5000, 'active', v_staff)
  returning id into v_deal;

  select count(*) into v_runs from public.automation_runs
   where automation_id = v_automation and status = 'success';
  if v_runs <> 1 then
    raise exception 'J6: deal_created automation ran % times (expected 1)', v_runs;
  end if;

  select count(*) into v_tasks from public.tasks
   where business_id = v_biz and title = 'J6 follow up the new deal';
  if v_tasks <> 1 then
    raise exception 'J6: the automation did not create its task (%)', v_tasks;
  end if;

  delete from public.automations where id = v_automation;
  raise notice 'OK  J6 CRM deal_created drives the automations engine';
end
$j6$;

-- ============================================================
-- J7. Inventory -> Automations (product_low_stock)
-- ============================================================
do $j7$
declare
  v_biz uuid := current_setting('modint.biz')::uuid;
  v_staff uuid := current_setting('modint.staff')::uuid;
  v_automation uuid;
  v_product uuid;
  v_runs int;
begin
  insert into public.automations
    (business_id, name, trigger_type, action_type, action_config, enabled, created_by)
  values (v_biz, 'J7 low stock -> task', 'product_low_stock', 'create_task',
          '{"title":"J7 reorder stock"}'::jsonb, true, v_staff)
  returning id into v_automation;

  insert into public.products (business_id, name, sku, price, stock, low_stock_threshold)
  values (v_biz, 'J7 Widget', 'J7-SKU', 100, 1, 5)
  returning id into v_product;

  select count(*) into v_runs from public.automation_runs
   where automation_id = v_automation and status = 'success';
  if v_runs <> 1 then
    raise exception 'J7: product_low_stock automation ran % times (expected 1)', v_runs;
  end if;

  delete from public.automations where id = v_automation;
  raise notice 'OK  J7 Inventory threshold crossing drives the automations engine';
end
$j7$;

-- ============================================================
-- J8. People -> Automations (leave_approved)
-- ============================================================
do $j8$
declare
  v_biz uuid := current_setting('modint.biz')::uuid;
  v_staff uuid := current_setting('modint.staff')::uuid;
  v_automation uuid;
  v_leave uuid;
  v_runs int;
begin
  insert into public.automations
    (business_id, name, trigger_type, action_type, action_config, enabled, created_by)
  values (v_biz, 'J8 leave approved -> task', 'leave_approved', 'create_task',
          '{"title":"J8 arrange cover"}'::jsonb, true, v_staff)
  returning id into v_automation;

  insert into public.leave_requests (business_id, staff_id, start_date, end_date, reason, status)
  values (v_biz, v_staff, CURRENT_DATE + 5, CURRENT_DATE + 7, 'J8 holiday', 'pending')
  returning id into v_leave;

  update public.leave_requests set status = 'approved' where id = v_leave;

  select count(*) into v_runs from public.automation_runs
   where automation_id = v_automation and status = 'success';
  if v_runs <> 1 then
    raise exception 'J8: leave_approved automation ran % times (expected 1)', v_runs;
  end if;

  delete from public.automations where id = v_automation;
  raise notice 'OK  J8 People leave approval drives the automations engine';
end
$j8$;

-- ============================================================
-- J9. Tasks -> Automations (task_due_soon) via the windowed detector
-- ============================================================
do $j9$
declare
  v_biz uuid := current_setting('modint.biz')::uuid;
  v_staff uuid := current_setting('modint.staff')::uuid;
  v_automation uuid;
  v_task uuid;
  v_emitted int;
  v_runs int;
begin
  insert into public.automations
    (business_id, name, trigger_type, action_type, action_config, enabled, created_by)
  values (v_biz, 'J9 due soon -> task', 'task_due_soon', 'create_task',
          '{"title":"J9 chase the deadline"}'::jsonb, true, v_staff)
  returning id into v_automation;

  insert into public.tasks (business_id, title, status, due_date, assignee_id)
  values (v_biz, 'J9 due tomorrow', 'todo', CURRENT_DATE + 1, v_staff)
  returning id into v_task;

  v_emitted := public.detect_tasks_due_soon(v_biz, 24);
  if v_emitted < 1 then
    raise exception 'J9: detector emitted nothing for a task due tomorrow';
  end if;

  select count(*) into v_runs from public.automation_runs
   where automation_id = v_automation and status = 'success';
  if v_runs <> 1 then
    raise exception 'J9: task_due_soon automation ran % times (expected 1)', v_runs;
  end if;

  -- Idempotent: a second sweep in the same day must not re-fire.
  perform public.detect_tasks_due_soon(v_biz, 24);
  select count(*) into v_runs from public.automation_runs
   where automation_id = v_automation;
  if v_runs <> 1 then
    raise exception 'J9: detector is not idempotent (runs=%)', v_runs;
  end if;

  delete from public.automations where id = v_automation;
  raise notice 'OK  J9 Tasks due-soon detector drives the automations engine once';
end
$j9$;

-- ============================================================
-- J10. Automation actions do what they claim (no false success)
-- ============================================================
do $j10$
declare
  v_biz uuid := current_setting('modint.biz')::uuid;
  v_staff uuid := current_setting('modint.staff')::uuid;
  v_automation uuid;
  v_deal uuid;
  v_run uuid;
  v_notifs int;
  v_stage text;
  v_status text;
  v_error text;
begin
  -- send_notification must create a notification row, not only a log line.
  insert into public.automations
    (business_id, name, trigger_type, action_type, action_config, enabled, created_by)
  values (v_biz, 'J10 notify', 'scheduled', 'send_notification',
          '{"title":"J10 heads up","message":"automation message"}'::jsonb, true, v_staff)
  returning id into v_automation;

  v_run := public.execute_automation_action(v_automation, '{}'::jsonb);
  select status into v_status from public.automation_runs where id = v_run;
  select count(*) into v_notifs from public.notifications
   where business_id = v_biz and title = 'J10 heads up';
  if v_status <> 'success' then
    raise exception 'J10: send_notification run status %', v_status;
  end if;
  if v_notifs <> 1 then
    raise exception 'J10: send_notification created % notifications (expected 1)', v_notifs;
  end if;
  delete from public.automations where id = v_automation;

  -- update_deal must actually move the deal.
  insert into public.deals (business_id, title, value, stage, owner_id)
  values (v_biz, 'J10 Deal', 1000, 'active', v_staff)
  returning id into v_deal;

  insert into public.automations
    (business_id, name, trigger_type, action_type, action_config, enabled, created_by)
  values (v_biz, 'J10 update deal', 'scheduled', 'update_deal',
          jsonb_build_object('deal_id', v_deal, 'stage', 'proposal'), true, v_staff)
  returning id into v_automation;

  v_run := public.execute_automation_action(v_automation, '{}'::jsonb);
  select stage into v_stage from public.deals where id = v_deal;
  if v_stage is distinct from 'proposal' then
    raise exception 'J10: update_deal left the deal at %', v_stage;
  end if;
  delete from public.automations where id = v_automation;

  -- An unknown action must be a FAILED run, never a success that did nothing.
  insert into public.automations
    (business_id, name, trigger_type, action_type, action_config, enabled, created_by)
  values (v_biz, 'J10 unknown', 'scheduled', 'teleport_the_office', '{}'::jsonb, true, v_staff)
  returning id into v_automation;

  v_run := public.execute_automation_action(v_automation, '{}'::jsonb);
  select status, error_message into v_status, v_error
    from public.automation_runs where id = v_run;
  if v_status <> 'failed' then
    raise exception 'J10: unknown action recorded status % (false success)', v_status;
  end if;
  if v_error is null or v_error not like '%Unsupported automation action%' then
    raise exception 'J10: unknown action error message is %', v_error;
  end if;
  delete from public.automations where id = v_automation;

  raise notice 'OK  J10 automation actions are real, and unknown actions fail loudly';
end
$j10$;

-- ============================================================
-- J11. Finance -> Cash Flow (the composed read)
-- Recording an invoice payment and approving an expense must both appear in the
-- cash flow surface the page reads. Runs as the business member because
-- record_invoice_payment resolves the actor through auth.uid().
-- ============================================================
begin;

select set_config(
  'request.jwt.claims',
  json_build_object('sub', current_setting('modint.user'))::text,
  true
);

set local role authenticated;

do $j11$
declare
  v_biz uuid := current_setting('modint.biz')::uuid;
  v_staff uuid := current_setting('modint.staff')::uuid;
  v_invoice uuid;
  v_payment jsonb;
  v_in numeric;
  v_out numeric;
  v_rows int;
begin
  insert into public.invoices
    (business_id, invoice_number, client_name, subtotal, total, status, due_date)
  values (v_biz, 'INV-J11', 'J11 Client', 10000, 10000, 'sent', CURRENT_DATE + 14)
  returning id into v_invoice;

  v_payment := public.record_invoice_payment(v_invoice, 4000, 'transfer', 'J11-REF', v_biz);
  if (v_payment->>'ok')::boolean is not true then
    raise exception 'J11: record_invoice_payment failed: %', v_payment;
  end if;

  insert into public.expense_claims
    (business_id, staff_id, amount, description, expense_date, status)
  values (v_biz, v_staff, 1500, 'J11 fuel', CURRENT_DATE, 'approved');

  select coalesce(sum(amount), 0) into v_in
    from public.business_cashflow(v_biz) where direction = 'in';
  select coalesce(sum(amount), 0) into v_out
    from public.business_cashflow(v_biz) where direction = 'out';
  select count(*) into v_rows from public.business_cashflow(v_biz);

  if v_in <> 4000 then
    raise exception 'J11: cash flow inflow is % (expected 4000)', v_in;
  end if;
  if v_out <> 1500 then
    raise exception 'J11: cash flow outflow is % (expected 1500)', v_out;
  end if;
  if v_rows < 2 then
    raise exception 'J11: composed cash flow returned % rows', v_rows;
  end if;

  raise notice 'OK  J11 Finance money movements reach the cash flow surface';
end
$j11$;

reset role;
commit;

-- ============================================================
-- J12. Tenant isolation and grants on the new surface
-- ============================================================
begin;

select set_config(
  'request.jwt.claims',
  json_build_object('sub', current_setting('modint.user'))::text,
  true
);

set local role authenticated;

do $j12$
declare
  v_biz uuid := current_setting('modint.biz')::uuid;
  v_other_biz uuid := current_setting('modint.other_biz')::uuid;
  v_own int;
  v_foreign int;
begin
  select count(*) into v_own from public.business_cashflow(v_biz);
  if v_own < 1 then
    raise exception 'J12: a member cannot read their own cash flow';
  end if;

  -- The canonical tenant closure (zzzz..._tenant_rpc_authorization_closure)
  -- prepends assert_business_access() to every business-scoped SECURITY DEFINER
  -- function, so a non-member is refused rather than served an empty set. Both
  -- outcomes are acceptable; leaking a single row is not.
  begin
    select count(*) into v_foreign from public.business_cashflow(v_other_biz);
  exception when insufficient_privilege then
    v_foreign := 0;
  end;
  if v_foreign <> 0 then
    raise exception 'J12: cross-tenant cash flow leaked % rows', v_foreign;
  end if;

  raise notice 'OK  J12 cash flow is member-scoped: own=% foreign=%', v_own, v_foreign;
end
$j12$;

-- Internal writers must not be callable from a browser session.
do $j13$
declare
  v_biz uuid := current_setting('modint.biz')::uuid;
  v_blocked boolean := false;
begin
  begin
    perform public.detect_tasks_due_soon(v_biz, 24);
  exception when insufficient_privilege then
    v_blocked := true;
  end;
  if not v_blocked then
    raise exception 'J13: detect_tasks_due_soon is callable by authenticated';
  end if;

  v_blocked := false;
  begin
    perform public.handler_global_business_event(gen_random_uuid());
  exception when insufficient_privilege then
    v_blocked := true;
  end;
  if not v_blocked then
    raise exception 'J13: handler_global_business_event is callable by authenticated';
  end if;

  raise notice 'OK  J13 internal automation writers are not callable by authenticated';
end
$j13$;

reset role;
rollback;

select 'ALL MODULE INTEGRATION ACCEPTANCE CHECKS PASSED' as result;
