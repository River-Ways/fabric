-- Contract regression for the final SECURITY DEFINER invoice RPC capability closure.
-- This verifies the database definitions and grants, not merely the frontend gate.

BEGIN;

DO $test$
DECLARE
  v_create_oid oid;
  v_payment_oid oid;
  v_create_definition text;
  v_payment_definition text;
BEGIN
  v_create_oid := to_regprocedure(
    'public.create_invoice(text,jsonb,numeric,boolean,numeric,text,text,text,text,timestamptz,boolean,text,text,uuid,uuid)'
  );
  v_payment_oid := to_regprocedure(
    'public.record_invoice_payment(uuid,numeric,text,text,uuid)'
  );

  IF v_create_oid IS NULL OR v_payment_oid IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: expected invoice RPC signature is missing';
  END IF;

  v_create_definition := upper(pg_get_functiondef(v_create_oid));
  v_payment_definition := upper(pg_get_functiondef(v_payment_oid));

  IF position('COALESCE(V_STAFF.ROLE, '''') NOT IN (''OWNER'', ''ADMIN'', ''MANAGER'')' IN v_create_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: create_invoice does not enforce invoices.create capability';
  END IF;

  IF position('COALESCE(V_STAFF.ROLE, '''') NOT IN (''OWNER'', ''ADMIN'')' IN v_payment_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: record_invoice_payment does not enforce invoices.approve capability';
  END IF;

  IF position('P_STAFF_ID IS DISTINCT FROM V_STAFF.ID' IN v_create_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: create_invoice permits unguarded staff attribution';
  END IF;

  IF has_function_privilege('anon', v_create_oid, 'EXECUTE')
     OR has_function_privilege('anon', v_payment_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: anon retains invoice mutation RPC execution';
  END IF;

  IF NOT has_function_privilege('authenticated', v_create_oid, 'EXECUTE')
     OR NOT has_function_privilege('authenticated', v_payment_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated invoice RPC grants were removed unexpectedly';
  END IF;

  RAISE NOTICE 'PASS: invoice RPC capability and execute-grant contracts';
END;
$test$;

-- Direct RPC negative controls: the database must reject roles that the
-- frontend matrix does not authorize, even when callers bypass the UI.
DO $fixture$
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

  INSERT INTO public.organizations (id, name)
  VALUES ('e5100000-0000-7000-8000-000000000001', 'Invoice Capability Probe')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('e5100000-0000-7000-8000-000000000002',
     'Invoice Capability Probe A', 'e5100000-0000-7000-8000-000000000001'),
    ('e5100000-0000-7000-8000-000000000007',
     'Invoice Capability Probe B', 'e5100000-0000-7000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email)
  VALUES
    ('e5100000-0000-7000-8000-000000000003', 'invoice-staff@probe.test'),
    ('e5100000-0000-7000-8000-000000000004', 'invoice-manager@probe.test'),
    ('e5100000-0000-7000-8000-000000000009', 'invoice-subordinate@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (
    id, business_id, user_id, name, full_name, email, role,
    member_kind, active, is_active
  ) VALUES
    ('e5100000-0000-7000-8000-000000000005',
     'e5100000-0000-7000-8000-000000000002',
     'e5100000-0000-7000-8000-000000000003',
     'Invoice Staff', 'Invoice Staff', 'invoice-staff@probe.test',
     'staff', 'staff', true, true),
    ('e5100000-0000-7000-8000-000000000006',
     'e5100000-0000-7000-8000-000000000002',
     'e5100000-0000-7000-8000-000000000004',
     'Invoice Manager', 'Invoice Manager', 'invoice-manager@probe.test',
     'manager', 'staff', true, true),
    -- The same identity is a lower-privilege member in a second business.
    ('e5100000-0000-7000-8000-000000000008',
     'e5100000-0000-7000-8000-000000000007',
     'e5100000-0000-7000-8000-000000000004',
     'Invoice Manager B', 'Invoice Manager B', 'invoice-manager-b@probe.test',
     'staff', 'staff', true, true),
    ('e5100000-0000-7000-8000-000000000010',
     'e5100000-0000-7000-8000-000000000002',
     'e5100000-0000-7000-8000-000000000009',
     'Invoice Subordinate', 'Invoice Subordinate', 'invoice-subordinate@probe.test',
     'staff', 'staff', true, true)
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
END;
$fixture$;

DO $negative$
DECLARE
  v_result jsonb;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e5100000-0000-7000-8000-000000000003', 'role', 'authenticated')::text,
    false
  );

  v_result := public.create_invoice(
    'Unauthorized staff invoice',
    '[{"description":"probe","quantity":1,"unit_price":1}]'::jsonb
  );
  IF v_result->>'error' IS DISTINCT FROM 'NOT_AUTHORIZED' THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary staff created an invoice through the direct RPC';
  END IF;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e5100000-0000-7000-8000-000000000004', 'role', 'authenticated')::text,
    false
  );

  v_result := public.record_invoice_payment(
    'e5100000-0000-7000-8000-000000000099',
    1,
    'manual',
    'invoice-capability-probe'
  );
  IF v_result->>'error' IS DISTINCT FROM 'BUSINESS_CONTEXT_REQUIRED' THEN
    RAISE EXCEPTION 'TEST FAIL: ambiguous multi-business actor context did not fail closed';
  END IF;

  v_result := public.record_invoice_payment(
    'e5100000-0000-7000-8000-000000000099',
    1,
    'manual',
    'invoice-capability-probe',
    'e5100000-0000-7000-8000-000000000002'
  );
  IF v_result->>'error' IS DISTINCT FROM 'NOT_AUTHORIZED' THEN
    RAISE EXCEPTION 'TEST FAIL: manager recorded an invoice payment through the direct RPC';
  END IF;

  v_result := public.create_invoice(
    'Manager cross-employee attribution probe',
    '[{"description":"probe","quantity":1,"unit_price":1}]'::jsonb,
    0, false, 0.05, null, null, null, null, null, false, null, 'NGN',
    'e5100000-0000-7000-8000-000000000010',
    'e5100000-0000-7000-8000-000000000002'
  );
  IF v_result->>'error' IS DISTINCT FROM 'NOT_AUTHORIZED' THEN
    RAISE EXCEPTION 'TEST FAIL: manager attributed an invoice to another staff member';
  END IF;

  RAISE NOTICE 'PASS: direct invoice RPC denials, attribution control, and ambiguous workspace fail-closed';
END;
$negative$;

ROLLBACK;
