-- Cashflow automation idempotency and tenant provenance regression.
-- Synthetic fixtures are rolled back after verification.

BEGIN;

DO $fixtures$
DECLARE
  trigger_row record;
BEGIN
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
  VALUES ('f1000000-0000-8000-8000-000000000003','cashflow-automation@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff(id,business_id,user_id,name,full_name,email,role,member_kind,active,is_active)
  VALUES (
    'f1000000-0000-8000-8000-000000000004',
    'f1000000-0000-8000-8000-000000000002',
    'f1000000-0000-8000-8000-000000000003',
    'Cashflow Automation Owner','Cashflow Automation Owner',
    'cashflow-automation@probe.test','owner','owner',true,true
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.automations(id,business_id,name,trigger_type,action_type,action_config,created_by,enabled)
  VALUES
    ('f1000000-0000-8000-8000-000000000005','f1000000-0000-8000-8000-000000000002',
     'Cashflow Idempotency A','deal_won','add_to_cashflow','{"type":"income","amount":500}'::jsonb,
     'f1000000-0000-8000-8000-000000000004',true),
    ('f1000000-0000-8000-8000-000000000006','f1000000-0000-8000-8000-000000000002',
     'Cashflow Idempotency B','deal_won','add_to_cashflow','{"type":"income","amount":500}'::jsonb,
     'f1000000-0000-8000-8000-000000000004',true)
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
END
$tenant_guard$;

ROLLBACK;
