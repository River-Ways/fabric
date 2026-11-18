-- Cashflow automation idempotency and tenant provenance regression.
-- Synthetic fixtures are rolled back after verification.

BEGIN;

DO $fixtures$
DECLARE
  trigger_row record;
BEGIN
  ALTER TABLE public.deals DISABLE TRIGGER deal_automation_trigger;
  ALTER TABLE public.staff DISABLE TRIGGER staff_automation_trigger;

  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'businesses'
      AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;

  INSERT INTO public.organizations(id,name)
  VALUES ('f1000000-0000-8000-8000-000000000001','Cashflow Idempotency Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses(id,name,organization_id)
  VALUES
    ('f1000000-0000-8000-8000-000000000002','Cashflow Idempotency A','f1000000-0000-8000-8000-000000000001'),
    ('f1000000-0000-8000-8000-000000000007','Cashflow Idempotency B','f1000000-0000-8000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users(id,email)
  VALUES
    ('f1000000-0000-8000-8000-000000000003','cashflow-automation@probe.test'),
    ('f1000000-0000-8000-8000-000000000008','cashflow-foreign@probe.test'),
    ('f1000000-0000-8000-8000-000000000017','cashflow-staff@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff(id,business_id,user_id,name,full_name,email,role,member_kind,active,is_active)
  VALUES (
    'f1000000-0000-8000-8000-000000000004',
    'f1000000-0000-8000-8000-000000000002',
    'f1000000-0000-8000-8000-000000000003',
    'Cashflow Automation Owner','Cashflow Automation Owner',
    'cashflow-automation@probe.test','owner','owner',true,true
  ),
  (
    'f1000000-0000-8000-8000-000000000009',
    'f1000000-0000-8000-8000-000000000007',
    'f1000000-0000-8000-8000-000000000008',
    'Cashflow Foreign User','Cashflow Foreign User',
    'cashflow-foreign@probe.test','staff','staff',true,true
  ),
  (
    'f1000000-0000-8000-8000-000000000018',
    'f1000000-0000-8000-8000-000000000002',
    'f1000000-0000-8000-8000-000000000017',
    'Cashflow Ordinary Staff','Cashflow Ordinary Staff',
    'cashflow-staff@probe.test','staff','staff',true,true
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.deals(id,business_id,title,value,stage,notes)
  VALUES (
    'f1000000-0000-8000-8000-000000000012',
    'f1000000-0000-8000-8000-000000000002',
    'Idempotent Deal Update',
    100,
    'qualified',
    NULL
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.automations(id,business_id,name,trigger_type,action_type,action_config,created_by,enabled)
  VALUES
    ('f1000000-0000-8000-8000-000000000005','f1000000-0000-8000-8000-000000000002',
     'Cashflow Idempotency A','deal_won','add_to_cashflow','{"type":"income","amount":500}'::jsonb,
     'f1000000-0000-8000-8000-000000000004',true),
    ('f1000000-0000-8000-8000-000000000006','f1000000-0000-8000-8000-000000000002',
     'Cashflow Idempotency B','deal_won','add_to_cashflow','{"type":"income","amount":500}'::jsonb,
     'f1000000-0000-8000-8000-000000000004',true),
    ('f1000000-0000-8000-8000-000000000010','f1000000-0000-8000-8000-000000000002',
     'Scheduled Notification A','schedule','send_notification',
     '{"user_id":"f1000000-0000-8000-8000-000000000003","title":"Automation Notice","message":"Hello from schedule"}'::jsonb,
     'f1000000-0000-8000-8000-000000000004',true),
    ('f1000000-0000-8000-8000-000000000011','f1000000-0000-8000-8000-000000000002',
     'Scheduled Notification Foreign','schedule','send_notification',
     '{"user_id":"f1000000-0000-8000-8000-000000000008","title":"Foreign Notice","message":"Must not be delivered"}'::jsonb,
     'f1000000-0000-8000-8000-000000000004',true),
    ('f1000000-0000-8000-8000-000000000013','f1000000-0000-8000-8000-000000000002',
     'Idempotent Deal Update','deal_won','update_deal',
     '{"deal_id":"f1000000-0000-8000-8000-000000000012","stage":"won","notes":"Updated once","value_change":25}'::jsonb,
     'f1000000-0000-8000-8000-000000000004',true),
    ('f1000000-0000-8000-8000-000000000014','f1000000-0000-8000-8000-000000000002',
     'Disabled Scheduled Notification','schedule','send_notification',
     '{"user_id":"f1000000-0000-8000-8000-000000000003","title":"Disabled Notice"}'::jsonb,
     'f1000000-0000-8000-8000-000000000004',false),
    ('f1000000-0000-8000-8000-000000000015','f1000000-0000-8000-8000-000000000002',
     'Disabled Deal Update','deal_won','update_deal',
     '{"deal_id":"f1000000-0000-8000-8000-000000000012","value_change":999}'::jsonb,
     'f1000000-0000-8000-8000-000000000004',false)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.automations(
    id,business_id,name,trigger_type,action_type,action_config,
    trigger_config,next_run_at,created_by,enabled
  )
  VALUES (
    'f1000000-0000-8000-8000-000000000016',
    'f1000000-0000-8000-8000-000000000002',
    'Legacy Scheduled Executor Probe',
    'scheduled',
    'send_notification',
    '{"user_id":"f1000000-0000-8000-8000-000000000003","title":"Legacy Scheduled Notice","message":"Canonical scheduler"}'::jsonb,
    '{"cron":"0 * * * *"}'::jsonb,
    now() - interval '1 minute',
    'f1000000-0000-8000-8000-000000000004',
    true
  )
  ON CONFLICT (id) DO NOTHING;

  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'businesses'
      AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses ENABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;
  -- Keep deal event delivery disabled for the remainder of this test; the
  -- transaction rollback restores it after the RPC idempotency assertions.
  ALTER TABLE public.staff ENABLE TRIGGER staff_automation_trigger;
END
$fixtures$;

-- Same automation + same source event may be delivered repeatedly, but it
-- produces one ledger entry. Different source events and different automations
-- remain distinct.
INSERT INTO public.cashflow_entries(
  business_id,type,category,amount,description,date,staff_id,
  source_automation_id,source_event_key
)
VALUES
  ('f1000000-0000-8000-8000-000000000002','income','Automation',500,'first delivery',CURRENT_DATE,
   'f1000000-0000-8000-8000-000000000004','f1000000-0000-8000-8000-000000000005','deal:123:updated-at-1')
ON CONFLICT (source_automation_id,source_event_key) DO NOTHING;

INSERT INTO public.cashflow_entries(
  business_id,type,category,amount,description,date,staff_id,
  source_automation_id,source_event_key
)
VALUES
  ('f1000000-0000-8000-8000-000000000002','income','Automation',500,'replayed delivery',CURRENT_DATE,
   'f1000000-0000-8000-8000-000000000004','f1000000-0000-8000-8000-000000000005','deal:123:updated-at-1'),
  ('f1000000-0000-8000-8000-000000000002','income','Automation',600,'new source event',CURRENT_DATE,
   'f1000000-0000-8000-8000-000000000004','f1000000-0000-8000-8000-000000000005','deal:123:updated-at-2'),
  ('f1000000-0000-8000-8000-000000000002','income','Automation',700,'another automation',CURRENT_DATE,
   'f1000000-0000-8000-8000-000000000004','f1000000-0000-8000-8000-000000000006','deal:123:updated-at-1')
ON CONFLICT (source_automation_id,source_event_key) DO NOTHING;

-- The shared run ledger deduplicates event delivery across SQL and Edge.
INSERT INTO public.automation_runs(automation_id,trigger_event,status,idempotency_key)
VALUES
  ('f1000000-0000-8000-8000-000000000005','{"event_key":"deal:123:updated-at-1"}'::jsonb,'running','deal:123:updated-at-1')
ON CONFLICT (automation_id,idempotency_key) DO NOTHING;

INSERT INTO public.automation_runs(automation_id,trigger_event,status,idempotency_key)
VALUES
  ('f1000000-0000-8000-8000-000000000005','{"event_key":"deal:123:updated-at-1"}'::jsonb,'running','deal:123:updated-at-1'),
  ('f1000000-0000-8000-8000-000000000005','{"event_key":"deal:123:updated-at-2"}'::jsonb,'running','deal:123:updated-at-2'),
  ('f1000000-0000-8000-8000-000000000006','{"event_key":"deal:123:updated-at-1"}'::jsonb,'running','deal:123:updated-at-1')
ON CONFLICT (automation_id,idempotency_key) DO NOTHING;

INSERT INTO public.automation_runs(automation_id,trigger_event,status,idempotency_key,executed_at)
SELECT
  'f1000000-0000-8000-8000-000000000010',
  jsonb_build_object('event_key','health-history-' || n::text),
  'success',
  'health-history-' || n::text,
  now() - n * interval '1 minute'
FROM generate_series(1,25) AS g(n)
ON CONFLICT (automation_id,idempotency_key) DO NOTHING;

INSERT INTO public.automation_runs(
  id,automation_id,trigger_event,status,idempotency_key,
  retry_count,max_retries,dead_lettered,executed_at,last_attempted_at
)
VALUES (
  'f1000000-0000-8000-8000-000000000019',
  'f1000000-0000-8000-8000-000000000010',
  '{"event_key":"dlq-owner-test"}'::jsonb,
  'failed',
  'dlq-owner-test',
  3,3,true,now(),now()
)
ON CONFLICT (id) DO NOTHING;

DO $assert_run_claims$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.automation_runs
  WHERE automation_id = 'f1000000-0000-8000-8000-000000000005'
    AND idempotency_key = 'deal:123:updated-at-1';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: duplicate automation event created multiple run claims';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.automation_runs
  WHERE idempotency_key = 'deal:123:updated-at-1';
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: same event key across distinct automations was incorrectly collapsed';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.automation_runs
  WHERE automation_id = 'f1000000-0000-8000-8000-000000000005';
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: distinct events for one automation were incorrectly collapsed';
  END IF;
END
$assert_run_claims$;

DO $disabled_automation_guards$
DECLARE
  v_value numeric;
BEGIN
  BEGIN
    PERFORM public.execute_automation_action(
      'f1000000-0000-8000-8000-000000000014',
      '{"event_key":"disabled-notification-event"}'::jsonb
    );
    RAISE EXCEPTION 'TEST FAIL: disabled scheduled automation executed';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: disabled automation cannot be executed';
  END;

  IF EXISTS (
    SELECT 1 FROM public.automation_runs
    WHERE automation_id = 'f1000000-0000-8000-8000-000000000014'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: disabled automation created a run claim';
  END IF;

  SELECT value INTO v_value
  FROM public.deals WHERE id='f1000000-0000-8000-8000-000000000012';
  BEGIN
    PERFORM public.apply_automation_deal_update(
      'f1000000-0000-8000-8000-000000000015',
      'f1000000-0000-8000-8000-000000000002',
      'f1000000-0000-8000-8000-000000000012',
      'disabled-direct-effect',
      NULL,
      NULL,
      999
    );
    RAISE EXCEPTION 'TEST FAIL: disabled deal automation applied a direct effect';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: disabled deal automation cannot apply a direct effect';
  END;

  IF EXISTS (
    SELECT 1 FROM public.automation_effects
    WHERE automation_id = 'f1000000-0000-8000-8000-000000000015'
      AND event_key = 'disabled-direct-effect'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: disabled automation created an effect receipt';
  END IF;

  IF (SELECT value FROM public.deals WHERE id='f1000000-0000-8000-8000-000000000012') IS DISTINCT FROM v_value THEN
    RAISE EXCEPTION 'TEST FAIL: disabled automation changed the deal value';
  END IF;
END
$disabled_automation_guards$;

DO $automation_health_access$
DECLARE
  v_health jsonb;
BEGIN
  IF has_function_privilege('anon', 'public.automation_health(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.automation_health(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: automation_health execute grants are not authenticated-only';
  END IF;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub','f1000000-0000-8000-8000-000000000017','role','authenticated')::text,
    true
  );
  SELECT public.automation_health('f1000000-0000-8000-8000-000000000002') INTO v_health;
  IF (v_health->>'authorized')::boolean IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary staff can read owner-only automation health';
  END IF;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub','f1000000-0000-8000-8000-000000000003','role','authenticated')::text,
    true
  );
  SELECT public.automation_health('f1000000-0000-8000-8000-000000000002') INTO v_health;
  IF (v_health->>'authorized')::boolean IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: business owner cannot read own automation health';
  END IF;
  IF jsonb_array_length(v_health->'recent_runs') > 20 THEN
    RAISE EXCEPTION 'TEST FAIL: automation health returned more than 20 recent runs';
  END IF;

  RAISE NOTICE 'PASS: automation health is owner-only and returns at most 20 recent runs';
END
$automation_health_access$;

DO $automation_dlq_owner_access$
DECLARE
  v_health jsonb;
  v_dead_lettered boolean;
  v_retry_count integer;
  v_next_retry_at timestamptz;
BEGIN
  IF has_function_privilege('anon', 'public.automation_health_with_dlq(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.automation_health_with_dlq(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.revive_dead_lettered_automation(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.revive_dead_lettered_automation(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: DLQ health/revival execute grants are not authenticated-only';
  END IF;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub','f1000000-0000-8000-8000-000000000017','role','authenticated')::text,
    true
  );
  SELECT public.automation_health_with_dlq('f1000000-0000-8000-8000-000000000002') INTO v_health;
  IF (v_health->>'authorized')::boolean IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary staff can read owner-only DLQ health';
  END IF;

  BEGIN
    PERFORM public.revive_dead_lettered_automation('f1000000-0000-8000-8000-000000000019');
    RAISE EXCEPTION 'TEST FAIL: ordinary staff revived a dead-lettered automation';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: ordinary staff cannot revive dead-lettered automations';
  END;

  SELECT dead_lettered,retry_count,next_retry_at
    INTO v_dead_lettered,v_retry_count,v_next_retry_at
  FROM public.automation_runs
  WHERE id='f1000000-0000-8000-8000-000000000019';
  IF v_dead_lettered IS DISTINCT FROM true OR v_retry_count <> 3 OR v_next_retry_at IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAIL: unauthorized revival changed the dead-lettered run';
  END IF;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub','f1000000-0000-8000-8000-000000000003','role','authenticated')::text,
    true
  );
  SELECT public.automation_health_with_dlq('f1000000-0000-8000-8000-000000000002') INTO v_health;
  IF (v_health->>'authorized')::boolean IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: business owner cannot read own DLQ health';
  END IF;
  IF jsonb_array_length(v_health->'dead_lettered') > 20 THEN
    RAISE EXCEPTION 'TEST FAIL: DLQ health returned more than 20 dead-lettered runs';
  END IF;

  PERFORM public.revive_dead_lettered_automation('f1000000-0000-8000-8000-000000000019');
  SELECT dead_lettered,retry_count,next_retry_at
    INTO v_dead_lettered,v_retry_count,v_next_retry_at
  FROM public.automation_runs
  WHERE id='f1000000-0000-8000-8000-000000000019';
  IF v_dead_lettered IS DISTINCT FROM false OR v_retry_count <> 0 OR v_next_retry_at IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: owner revival did not reset the dead-lettered run';
  END IF;

  RAISE NOTICE 'PASS: DLQ health and revival are owner-only and state-bound';
END
$automation_dlq_owner_access$;

DO $scheduler_contract$
DECLARE
  v_legacy_job_count integer;
  v_legacy_executor_callable boolean;
BEGIN
  v_legacy_executor_callable :=
    has_function_privilege('anon', 'public.run_due_automations()', 'EXECUTE')
    OR has_function_privilege('authenticated', 'public.run_due_automations()', 'EXECUTE')
    OR has_function_privilege('service_role', 'public.run_due_automations()', 'EXECUTE');
  IF v_legacy_executor_callable THEN
    RAISE EXCEPTION 'TEST FAIL: legacy SECURITY DEFINER scheduler remains executable by API roles';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.automations
    WHERE trigger_type = 'scheduled'
      AND enabled = true
      AND next_run_at IS NULL
      AND NULLIF(trigger_config->>'cron', '') IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: enabled legacy scheduled automation has no next_run_at';
  END IF;

  IF to_regclass('cron.job') IS NOT NULL THEN
    SELECT count(*) INTO v_legacy_job_count
    FROM cron.job
    WHERE jobname = 'avenize-scheduled-automations';
    IF v_legacy_job_count > 0 THEN
      RAISE EXCEPTION 'TEST FAIL: legacy duplicate automation cron job remains';
    END IF;

    SELECT count(*) INTO v_legacy_job_count
    FROM cron.job
    WHERE jobname = 'avenize-due-automations';
    IF v_legacy_job_count = 0 THEN
      RAISE EXCEPTION 'TEST FAIL: canonical automation cron job is missing';
    END IF;
  END IF;
  RAISE NOTICE 'PASS: scheduled automations use the canonical next_run_at executor';
END
$scheduler_contract$;

DO $legacy_scheduled_executor$
DECLARE
  v_status text;
  v_idempotency_key text;
  v_next_run_at timestamptz;
  v_notification_count integer;
BEGIN
  PERFORM public.execute_due_automations();

  SELECT status,idempotency_key
    INTO v_status,v_idempotency_key
  FROM public.automation_runs
  WHERE automation_id = 'f1000000-0000-8000-8000-000000000016'
  ORDER BY created_at DESC
  LIMIT 1;

  IF v_status IS DISTINCT FROM 'success' OR v_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: legacy scheduled automation did not execute through the canonical idempotent scheduler';
  END IF;

  SELECT next_run_at INTO v_next_run_at
  FROM public.automations
  WHERE id = 'f1000000-0000-8000-8000-000000000016';
  IF v_next_run_at <= now() THEN
    RAISE EXCEPTION 'TEST FAIL: canonical scheduler did not advance next_run_at';
  END IF;

  SELECT count(*) INTO v_notification_count
  FROM public.notifications
  WHERE business_id = 'f1000000-0000-8000-8000-000000000002'
    AND user_id = 'f1000000-0000-8000-8000-000000000003'
    AND title = 'Legacy Scheduled Notice';
  IF v_notification_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: legacy scheduled automation did not produce exactly one notification';
  END IF;

  RAISE NOTICE 'PASS: legacy scheduled automations execute once through the canonical queue';
END
$legacy_scheduled_executor$;

DO $scheduled_actions$
DECLARE
  v_first_run uuid;
  v_second_run uuid;
  v_run_status text;
  v_notification_count integer;
BEGIN
  v_first_run := public.execute_automation_action(
    'f1000000-0000-8000-8000-000000000010',
    '{"event_key":"schedule:f1000000-0000-8000-8000-000000000010:2026-11-15T10:00:00Z"}'::jsonb
  );
  v_second_run := public.execute_automation_action(
    'f1000000-0000-8000-8000-000000000010',
    '{"event_key":"schedule:f1000000-0000-8000-8000-000000000010:2026-11-15T10:00:00Z"}'::jsonb
  );
  IF v_first_run IS DISTINCT FROM v_second_run THEN
    RAISE EXCEPTION 'TEST FAIL: duplicate scheduled event did not reuse the same automation run';
  END IF;

  SELECT count(*) INTO v_notification_count
  FROM public.notifications
  WHERE business_id = 'f1000000-0000-8000-8000-000000000002'
    AND user_id = 'f1000000-0000-8000-8000-000000000003'
    AND title = 'Automation Notice';
  IF v_notification_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: scheduled notification was not delivered exactly once';
  END IF;

  v_first_run := public.execute_automation_action(
    'f1000000-0000-8000-8000-000000000011',
    '{"event_key":"schedule:f1000000-0000-8000-8000-000000000011:2026-11-15T10:00:00Z"}'::jsonb
  );
  SELECT status INTO v_run_status FROM public.automation_runs WHERE id = v_first_run;
  IF v_run_status IS DISTINCT FROM 'failed' THEN
    RAISE EXCEPTION 'TEST FAIL: cross-business notification recipient was not rejected';
  END IF;

  SELECT count(*) INTO v_notification_count
  FROM public.notifications
  WHERE business_id = 'f1000000-0000-8000-8000-000000000002'
    AND title = 'Foreign Notice';
  IF v_notification_count <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: cross-business notification was delivered';
  END IF;

  RAISE NOTICE 'PASS: scheduled notifications are idempotent and tenant-bound';
END
$scheduled_actions$;

DO $deal_idempotency$
DECLARE
  v_first_run uuid;
  v_second_run uuid;
  v_value numeric;
  v_stage text;
  v_notes text;
  v_effect_count integer;
BEGIN
  v_first_run := public.execute_automation_action(
    'f1000000-0000-8000-8000-000000000013',
    '{"deal_id":"f1000000-0000-8000-8000-000000000012","event_key":"deal:f1000000-0000-8000-8000-000000000012:stage-change:update-deal"}'::jsonb
  );
  v_second_run := public.execute_automation_action(
    'f1000000-0000-8000-8000-000000000013',
    '{"deal_id":"f1000000-0000-8000-8000-000000000012","event_key":"deal:f1000000-0000-8000-8000-000000000012:stage-change:update-deal"}'::jsonb
  );
  IF v_first_run IS DISTINCT FROM v_second_run THEN
    RAISE EXCEPTION 'TEST FAIL: repeated deal event did not reuse its automation run';
  END IF;

  SELECT value,stage,notes INTO v_value,v_stage,v_notes
  FROM public.deals WHERE id='f1000000-0000-8000-8000-000000000012';
  IF v_value <> 125 OR v_stage <> 'won' OR v_notes <> 'Updated once' THEN
    RAISE EXCEPTION 'TEST FAIL: deal update was not applied exactly once';
  END IF;

  PERFORM public.apply_automation_deal_update(
    'f1000000-0000-8000-8000-000000000013',
    'f1000000-0000-8000-8000-000000000002',
    'f1000000-0000-8000-8000-000000000012',
    'deal-effect:direct-test',
    NULL,
    NULL,
    10
  );
  PERFORM public.apply_automation_deal_update(
    'f1000000-0000-8000-8000-000000000013',
    'f1000000-0000-8000-8000-000000000002',
    'f1000000-0000-8000-8000-000000000012',
    'deal-effect:direct-test',
    NULL,
    NULL,
    10
  );

  SELECT value INTO v_value
  FROM public.deals WHERE id='f1000000-0000-8000-8000-000000000012';
  SELECT count(*) INTO v_effect_count
  FROM public.automation_effects
  WHERE automation_id='f1000000-0000-8000-8000-000000000013'
    AND event_key='deal-effect:direct-test';
  IF v_value <> 135 OR v_effect_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: direct deal effect receipt did not prevent a duplicate value increment';
  END IF;

  RAISE NOTICE 'PASS: deal updates are tenant-bound and idempotent at the effect boundary';
END
$deal_idempotency$;

DO $assert_unique$
DECLARE
  v_count integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.cashflow_entries
  WHERE source_event_key = 'deal:123:updated-at-1';
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: same automation replay duplicated or different automation was collapsed';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.cashflow_entries
  WHERE source_automation_id = 'f1000000-0000-8000-8000-000000000005';
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: same automation did not preserve distinct source events';
  END IF;
END
$assert_unique$;

-- Existing/manual cashflow entries may leave both provenance fields NULL.
INSERT INTO public.cashflow_entries(business_id,type,category,amount,date)
VALUES
  ('f1000000-0000-8000-8000-000000000002','expense','Manual',25,CURRENT_DATE),
  ('f1000000-0000-8000-8000-000000000002','expense','Manual',30,CURRENT_DATE);

DO $assert_legacy$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.cashflow_entries
  WHERE business_id = 'f1000000-0000-8000-8000-000000000002'
    AND source_automation_id IS NULL AND source_event_key IS NULL
    AND category = 'Manual';
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: legacy/manual cashflow entries with NULL provenance were not preserved';
  END IF;
END
$assert_legacy$;

DO $tenant_guard$
BEGIN
  BEGIN
    INSERT INTO public.cashflow_entries(
      business_id,type,category,amount,date,source_automation_id,source_event_key
    )
    VALUES (
      'f1000000-0000-8000-8000-000000000007','income','Automation',500,CURRENT_DATE,
      'f1000000-0000-8000-8000-000000000005','cross-business-event'
    );
    RAISE EXCEPTION 'TEST FAIL: cashflow source automation was accepted across businesses';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: cashflow automation provenance is tenant-bound';
  END;

  BEGIN
    INSERT INTO public.cashflow_entries(
      business_id,type,category,amount,date,source_automation_id
    )
    VALUES (
      'f1000000-0000-8000-8000-000000000002','income','Automation',500,CURRENT_DATE,
      'f1000000-0000-8000-8000-000000000005'
    );
    RAISE EXCEPTION 'TEST FAIL: partial automation provenance was accepted';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    RAISE NOTICE 'PASS: incomplete automation provenance is rejected';
  END;

  BEGIN
    INSERT INTO public.cashflow_entries(
      business_id,type,category,amount,date,source_automation_id,source_event_key
    )
    VALUES (
      'f1000000-0000-8000-8000-000000000002','income','Automation',500,CURRENT_DATE,
      'f1000000-0000-8000-8000-000000000013','wrong-action-type'
    );
    RAISE EXCEPTION 'TEST FAIL: non-cashflow automation was accepted as cashflow provenance';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: cashflow provenance requires add_to_cashflow action type';
  END;
END
$tenant_guard$;

ROLLBACK;
