-- LOCAL/STAGING ONLY: manual invoice payments must satisfy the live payment
-- type/method/description constraints, and reconciliation must avoid invalid
-- "partially_paid"/"issued" statuses. Entire fixture is rolled back.
\set ON_ERROR_STOP on
begin;

do $$
declare
  v_business uuid := 'aaaadddd-0000-4000-8000-000000000001';
  v_invoice uuid := 'aaaadddd-0000-4000-8000-000000000002';
  v_user uuid := 'aaaadddd-0000-4000-8000-000000000003';
  v_result jsonb;
  v_payment public.payments%rowtype;
  v_paid numeric;
  v_balance numeric;
  v_status text;
begin
  insert into auth.users(id,email) values(v_user,'invoice-fixture@example.com')
    on conflict (id) do nothing;
  insert into public.businesses(id,name) values(v_business,'Invoice constraint fixture')
    on conflict (id) do nothing;
  insert into public.staff(business_id,user_id,name,email,role,active,is_active)
    values(v_business,v_user,'Invoice Fixture','invoice-fixture@example.com','owner',true,true);
  perform set_config('request.jwt.claims',json_build_object('sub',v_user)::text,true);

  insert into public.invoices(
    id,business_id,client_name,subtotal,tax,total,status,currency,amount_paid,balance
  ) values (v_invoice,v_business,'Fixture Client',100,0,100,'sent','USD',0,100);

  v_result := public.record_invoice_payment(
    v_invoice, 50, 'cash', 'manual-invoice-20261021', v_business
  );
  if v_result->>'ok' <> 'true' then
    raise exception 'record_invoice_payment failed: %',v_result;
  end if;

  select * into v_payment from public.payments
  where business_id=v_business and reference='manual-invoice-20261021';
  if v_payment.id is null or v_payment.type <> 'income' or
     v_payment.payment_type <> 'receive' or v_payment.method <> 'cash' or
     v_payment.description is null or v_payment.currency <> 'USD' then
    raise exception 'Recorded invoice payment violates accounting contract';
  end if;

  -- A duplicate reference can only be replayed for the exact original
  -- invoice, amount, currency and method. Different destinations must fail.
  v_result := public.record_invoice_payment(
    v_invoice, 50, 'cash', 'manual-invoice-20261021', v_business
  );
  if v_result->>'ok' <> 'true' or v_result->>'already' <> 'true' then
    raise exception 'Exact replay should be idempotent, got %',v_result;
  end if;
  v_result := public.record_invoice_payment(
    v_invoice, 40, 'cash', 'manual-invoice-20261021', v_business
  );
  if v_result->>'error' <> 'PAYMENT_REFERENCE_CONFLICT' then
    raise exception 'Reference reused for another amount was accepted: %',v_result;
  end if;
  v_result := public.record_invoice_payment(
    v_invoice, 50, 'card', 'manual-invoice-20261021', v_business
  );
  if v_result->>'error' <> 'PAYMENT_REFERENCE_CONFLICT' then
    raise exception 'Reference reused with another payment method was accepted: %',v_result;
  end if;

  v_result := public.reconcile_invoice_payment(v_invoice);
  select amount_paid,balance,status into v_paid,v_balance,v_status
    from public.invoices where id=v_invoice;
  if v_paid <> 50 or v_balance <> 50 or v_status <> 'sent' then
    raise exception 'Reconciliation amounts/status incorrect: %,%,%', v_paid,v_balance,v_status;
  end if;
  raise notice 'INVOICE CONSTRAINT LOCAL TEST PASS';
end $$;

rollback;
