-- Reconcile every permission used by the River Ways RPC overrides. Each
-- replacement must preserve the complete map; unknown permissions fail closed.
create or replace function public.has_riverways_permission(p_permission text)
returns boolean
language sql
security definer
set search_path = public, auth, pg_temp
as $$
  select
    coalesce(public.is_riverways_admin(), false)
    and exists (
      select 1
      from public.riverways_platform_role_grants g
      where g.user_id = auth.uid()
        and g.revoked_at is null
        and case p_permission
          when 'platform.governance' then g.role_key = 'platform_owner'
          when 'platform.accounts.read' then g.role_key in ('platform_owner','platform_admin')
          when 'platform.errors.read' then g.role_key in ('platform_owner','platform_admin')
          when 'platform.ai_activity.read' then g.role_key in ('platform_owner','platform_admin')
          when 'platform.errors.read' then g.role_key in ('platform_owner','platform_admin')
          when 'platform.operations.read' then g.role_key in ('platform_owner','platform_admin','auditor')
          when 'platform.accounts.manage' then g.role_key in ('platform_owner','platform_admin')
          when 'security.reports.read' then g.role_key in ('platform_owner','security_admin')
          when 'security.reports.manage' then g.role_key in ('platform_owner','security_admin')
          when 'security.audit.read' then g.role_key in ('platform_owner','security_admin','auditor')
          when 'support.cases.read' then g.role_key in ('platform_owner','platform_admin','support_operator')
          when 'finance.operations' then g.role_key in ('platform_owner','finance_admin')
          when 'platform.audit.read' then g.role_key in ('platform_owner','auditor')
          when 'platform.activity.read' then g.role_key in ('platform_owner','platform_admin')
          when 'platform.org_activity.read' then g.role_key in ('platform_owner','platform_admin')
          when 'platform.integrity.read' then g.role_key in ('platform_owner','platform_admin')
          when 'platform.user_activity.read' then g.role_key = 'platform_owner'
          when 'platform.global_search.read' then g.role_key = 'platform_owner'
          when 'finance.payment.confirm' then g.role_key in ('platform_owner','finance_admin')
          else false
        end
    );
$$;

-- Payment confirmation changes entitlement and writes a payment record. Keep
-- the existing row lock, transaction atomicity and confirmed_by/confirmed_at
-- audit fields, but require the explicit finance confirmation capability.
create or replace function public.confirm_plan_payment(p_reference text)
returns jsonb as $$
declare
  v_request public.payment_requests;
begin
  if not public.has_riverways_permission('finance.payment.confirm') then
    return jsonb_build_object('ok', false, 'authorized', false);
  end if;

  if p_reference is null or length(trim(p_reference)) = 0 or length(p_reference) > 128 then
    return jsonb_build_object('ok', false, 'error', 'Invalid payment reference');
  end if;
  if auth.uid() is null then
    return jsonb_build_object('ok', false, 'authorized', false);
  end if;

  select * into v_request
  from public.payment_requests
  where reference = p_reference
  for update;

  if v_request is null then
    return jsonb_build_object('ok', false, 'error', 'Payment request not found');
  end if;
  if v_request.status = 'confirmed' then
    return jsonb_build_object('ok', true, 'already', true);
  end if;
  if v_request.status <> 'pending' then
    return jsonb_build_object('ok', false, 'error', 'Payment request is ' || v_request.status);
  end if;

  update public.payment_requests
  set status = 'confirmed', confirmed_by = auth.uid(), confirmed_at = now(), updated_at = now()
  where id = v_request.id;

  insert into public.business_subscriptions (
    business_id, provider, plan_code, plan_name, status, billing_cycle,
    amount_cents, currency, start_date, next_billing_date, seats_included
  ) values (
    v_request.business_id,
    'manual',
    v_request.plan_code,
    initcap(v_request.plan_code),
    'active',
    v_request.billing_cycle,
    v_request.amount_cents,
    v_request.currency,
    now(),
    now() + case when v_request.billing_cycle = 'yearly' then interval '1 year' else interval '1 month' end,
    5
  )
  on conflict (business_id) do update set
    provider = 'manual',
    plan_code = excluded.plan_code,
    plan_name = excluded.plan_name,
    status = 'active',
    billing_cycle = excluded.billing_cycle,
    amount_cents = excluded.amount_cents,
    currency = excluded.currency,
    start_date = excluded.start_date,
    next_billing_date = excluded.next_billing_date,
    cancelled_at = null;

  insert into public.subscription_payments (business_id, provider, amount_cents, currency, status, description, paid_at)
  values (
    v_request.business_id,
    'manual',
    v_request.amount_cents,
    v_request.currency,
    'successful',
    initcap(v_request.plan_code) || ' plan (' || v_request.billing_cycle || ') — manual transfer ' || v_request.reference,
    now()
  );

  return jsonb_build_object('ok', true, 'business_id', v_request.business_id, 'plan_code', v_request.plan_code);
end;
$$ language plpgsql security definer set search_path = public, pg_temp;

-- Sensitive SECURITY DEFINER RPCs must never inherit PUBLIC/anon execution.
REVOKE ALL ON FUNCTION public.confirm_plan_payment(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.confirm_plan_payment(text) TO authenticated, service_role;
