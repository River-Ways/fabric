-- Regression: create_invoice must accept an omitted p_business_id.
--
-- Defect: p_business_id is declared DEFAULT NULL and the body resolves the
-- caller's business from get_current_staff(), but assert_business_access(NULL)
-- raised NOT_AUTHORIZED as the first statement, so the documented optional call
-- could never succeed. The raise was then flattened to INVOICE_CREATE_FAILED.
--
-- Fix: supabase/migrations/20261217130000_invoice_rpc_optional_business_scope.sql
--
-- The negative controls matter more than the positive one: this must prove the
-- fix did not open a cross-tenant write path.

\set ON_ERROR_STOP on

DO $suite$
DECLARE
  v_org      UUID := '0e650000-0000-4000-8000-000000000001';
  v_biz      UUID := '0e650000-0000-4000-8000-000000000002';
  v_biz2     UUID := '0e650000-0000-4000-8000-000000000003';
  v_user     UUID := '0e650000-0000-4000-8000-000000000004';
  v_staff    UUID := '0e650000-0000-4000-8000-000000000005';
  v_outsider UUID := '0e650000-0000-4000-8000-000000000006';
  v_res      JSONB;
  v_n        INT;
  v_bid      UUID;
BEGIN
  -- self-isolating: clear our own residue so the suite is re-runnable
  DELETE FROM public.invoice_items
   WHERE invoice_id IN (SELECT id FROM public.invoices WHERE business_id IN (v_biz, v_biz2));
  DELETE FROM public.invoices WHERE business_id IN (v_biz, v_biz2);
  DELETE FROM public.staff WHERE business_id IN (v_biz, v_biz2);
  DELETE FROM public.businesses WHERE id IN (v_biz, v_biz2);
  DELETE FROM public.organizations WHERE id = v_org;
  DELETE FROM auth.users WHERE id IN (v_user, v_outsider);

  INSERT INTO public.organizations (id, name) VALUES (v_org, 'Invoice Scope Org');
  INSERT INTO auth.users (id, email) VALUES
    (v_user, 'invoice-scope@example.test'),
    (v_outsider, 'invoice-outsider@example.test');
  INSERT INTO public.businesses (id, name, organization_id) VALUES
    (v_biz,  'Invoice Scope Ltd',  v_org),
    (v_biz2, 'Invoice Foreign Ltd', v_org);
  INSERT INTO public.staff (id, business_id, user_id, name, email, role)
  VALUES (v_staff, v_biz, v_user, 'Invoice Owner', 'invoice-scope@example.test', 'owner');

  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_user::text)::text, false);

  ---------------------------------------------------------------------------
  -- CONTROL 0 -- identity actually resolves. Without this the rest proves
  -- nothing, because every guard keys off get_current_staff().
  ---------------------------------------------------------------------------
  SELECT business_id INTO v_bid FROM public.get_current_staff();
  IF v_bid IS DISTINCT FROM v_biz THEN
    RAISE EXCEPTION 'FAIL control0: get_current_staff() resolved % not %', v_bid, v_biz;
  END IF;

  ---------------------------------------------------------------------------
  -- CASE A -- the defect. Omit p_business_id entirely.
  -- 2 x 100000 + 7.5% VAT must be 215000, server-derived.
  ---------------------------------------------------------------------------
  v_res := public.create_invoice(
    p_client_name => 'Optional Scope Customer',
    p_client_email => 'customer@example.test',
    p_items => '[{"description":"line","quantity":2,"unit_price":100000}]'::jsonb,
    p_vat_rate => 0.075
  );
  IF COALESCE((v_res->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'FAIL A: omitted p_business_id was refused: %', v_res;
  END IF;
  IF (v_res->>'total')::numeric <> 215000 THEN
    RAISE EXCEPTION 'FAIL A: total was %, expected 215000 (server-derived)', v_res->>'total';
  END IF;
  IF (v_res->>'subtotal')::numeric <> 200000 THEN
    RAISE EXCEPTION 'FAIL A: subtotal was %, expected 200000', v_res->>'subtotal';
  END IF;

  SELECT business_id INTO v_bid FROM public.invoices WHERE id = (v_res->>'invoice_id')::uuid;
  IF v_bid IS DISTINCT FROM v_biz THEN
    RAISE EXCEPTION 'FAIL A: invoice landed in % not the caller business %', v_bid, v_biz;
  END IF;

  ---------------------------------------------------------------------------
  -- CASE B -- explicit own business still works.
  ---------------------------------------------------------------------------
  v_res := public.create_invoice(
    p_client_name => 'Explicit Scope Customer',
    p_items => '[{"description":"line","quantity":1,"unit_price":50000}]'::jsonb,
    p_business_id => v_biz
  );
  IF COALESCE((v_res->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'FAIL B: explicit own p_business_id was refused: %', v_res;
  END IF;

  ---------------------------------------------------------------------------
  -- CASE C -- NEGATIVE CONTROL: forged foreign business must be refused and
  -- must write nothing. This is the assertion that proves the fix did not
  -- weaken tenant isolation.
  ---------------------------------------------------------------------------
  v_res := public.create_invoice(
    p_client_name => 'Forged Tenant Customer',
    p_items => '[{"description":"line","quantity":1,"unit_price":999999}]'::jsonb,
    p_business_id => v_biz2
  );
  IF COALESCE((v_res->>'ok')::boolean, true) IS TRUE THEN
    RAISE EXCEPTION 'FAIL C: create_invoice accepted a foreign business_id: %', v_res;
  END IF;
  SELECT count(*) INTO v_n FROM public.invoices WHERE business_id = v_biz2;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'FAIL C: % invoice row(s) written into the foreign business', v_n;
  END IF;

  ---------------------------------------------------------------------------
  -- CASE D -- NEGATIVE CONTROL: caller with no staff row is refused.
  ---------------------------------------------------------------------------
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_outsider::text)::text, false);
  v_res := public.create_invoice(
    p_client_name => 'No Membership Customer',
    p_items => '[{"description":"line","quantity":1,"unit_price":1000}]'::jsonb
  );
  IF COALESCE((v_res->>'ok')::boolean, true) IS TRUE THEN
    RAISE EXCEPTION 'FAIL D: a caller with no staff row created an invoice: %', v_res;
  END IF;
  IF COALESCE(v_res->>'error', '') <> 'NOT_AUTHORIZED' THEN
    RAISE EXCEPTION 'FAIL D: expected NOT_AUTHORIZED, got %', v_res->>'error';
  END IF;

  PERFORM set_config('request.jwt.claims', '', false);

  RAISE NOTICE 'PASS: create_invoice optional business scope (4 cases, 2 negative controls)';
END
$suite$;
