-- Normalize transactional email links to the canonical production app host.
-- Legacy URLs remain supported by the Cloudflare Worker, but new emails must never
-- teach customers the retired application hostname.

create or replace function public.queue_payment_lifecycle_email()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_recipient text;
  v_template text;
  v_amount text;
begin
  if new.status = old.status then return new; end if;
  if new.status not in ('success', 'failed') then return new; end if;

  v_template := case when new.status = 'success' then 'payment_receipt' else 'payment_failed' end;
  v_amount := coalesce(
    to_char(coalesce(new.amount_cents, 0) / 100.0, 'FM999,999,990.00') || ' ' || new.currency,
    new.currency
  );

  select s.email into v_recipient
    from public.staff s
   where s.business_id = new.business_id
     and s.user_id = new.user_id
     and s.email is not null
   limit 1;

  if v_recipient is null then
    select s.email into v_recipient
      from public.staff s
     where s.business_id = new.business_id
       and s.role = 'owner'
       and s.active
       and s.email is not null
     order by s.created_at
     limit 1;
  end if;

  perform public.queue_email(
    new.business_id,
    v_template,
    v_recipient,
    jsonb_build_object(
      'amount', v_amount,
      'plan_name', coalesce(new.plan_code, 'plan'),
      'billing_cycle', coalesce(new.billing_cycle, ''),
      'reference', new.provider_reference,
      'app_url', 'https://app.avenize.com/app/settings/subscription'
    ),
    new.user_id
  );
  return new;
exception when others then
  return new;
end;
$$;

create or replace function public.queue_subscription_lifecycle_email()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_recipient text;
  v_template text;
begin
  if tg_op = 'UPDATE' and new.status is not distinct from old.status then return new; end if;

  if new.status = 'active' then
    v_template := 'subscription_activated';
  elsif new.status in ('cancelled', 'expired') then
    v_template := 'subscription_cancelled';
  else
    return new;
  end if;

  select s.email into v_recipient
    from public.staff s
   where s.business_id = new.business_id
     and s.role = 'owner'
     and s.active
     and s.email is not null
   order by s.created_at
   limit 1;

  perform public.queue_email(
    new.business_id,
    v_template,
    v_recipient,
    jsonb_build_object(
      'plan_name', new.plan_name,
      'next_billing_date', coalesce(to_char(new.next_billing_date, 'YYYY-MM-DD'), '—'),
      'access_until', coalesce(to_char(new.next_billing_date, 'YYYY-MM-DD'), 'the end of the paid period'),
      'app_url', 'https://app.avenize.com/app/settings/subscription'
    ),
    null
  );
  return new;
exception when others then
  return new;
end;
$$;
