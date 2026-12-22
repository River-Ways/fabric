-- Decouple payment settlement from entitlement provisioning.
--
-- Today the webhook settles the ledger, then upserts business_subscriptions,
-- whose AFTER trigger provisions business_entitlements. A provisioning failure
-- therefore surfaces inside the payment path.
--
-- The outbox makes the two independent:
--   * settlement (payment_transactions -> 'success') enqueues a job in the SAME
--     statement, so a settled payment always has a durable provisioning record;
--   * a worker provisions from the job, records status, and can be retried;
--   * nothing here re-decides verification: the job is only created from a row
--     the verified webhook already settled, so webhook authenticity, amount
--     verification and idempotency are inherited, not reimplemented.
create table if not exists public.entitlement_provisioning_jobs (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  source_payment_id uuid not null references public.payment_transactions(id) on delete cascade,
  plan_code text not null,
  status text not null default 'pending' check (status in ('pending','provisioned','failed')),
  attempts integer not null default 0,
  last_error text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  provisioned_at timestamptz,
  constraint entitlement_provisioning_jobs_source_payment_key unique (source_payment_id)
);

alter table public.entitlement_provisioning_jobs enable row level security;
revoke all on public.entitlement_provisioning_jobs from anon, authenticated;

-- Enqueue atomically with settlement. The condition mirrors the webhook's own
-- verified-settlement update, so only a genuinely settled subscription payment
-- can create work.
create or replace function public.enqueue_entitlement_provisioning()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'success' and new.kind in ('subscription', 'subscription_checkout') then
    insert into public.entitlement_provisioning_jobs (business_id, source_payment_id, plan_code)
    values (new.business_id, new.id, coalesce(new.plan_code, 'starter'))
    on conflict (source_payment_id) do nothing;
  end if;
  return new;
end;
$$;

drop trigger if exists enqueue_entitlement_provisioning on public.payment_transactions;
create trigger enqueue_entitlement_provisioning
  after update of status on public.payment_transactions
  for each row execute function public.enqueue_entitlement_provisioning();

-- Worker: claim, provision, verify, record. Idempotent by source_payment_id and
-- by re-running a provisioned job (no-op).
create or replace function public.process_entitlement_provisioning(p_limit integer default 10)
returns table (job_id uuid, outcome text, detail text)
language plpgsql security definer set search_path = public as $$
declare r record; v_ok boolean;
begin
  for r in
    select * from public.entitlement_provisioning_jobs
     where status in ('pending', 'failed') and attempts < 5
     order by created_at
     for update skip locked
     limit greatest(p_limit, 0)
  loop
    begin
      insert into public.business_entitlements (business_id, plan, features, updated_at)
      values (r.business_id, r.plan_code, public.get_plan_features(r.plan_code), now())
      on conflict (business_id) do update
        set plan = excluded.plan, features = excluded.features, updated_at = now();

      -- Criterion 6: never report provisioned before the entitlement is verified.
      select exists (
        select 1 from public.business_entitlements e
         where e.business_id = r.business_id and e.plan = r.plan_code
      ) into v_ok;
      if not v_ok then
        raise exception 'entitlement verification failed for business %', r.business_id;
      end if;

      update public.entitlement_provisioning_jobs
         set status = 'provisioned', provisioned_at = now(), attempts = attempts + 1,
             last_error = null, updated_at = now()
       where id = r.id;
      job_id := r.id; outcome := 'provisioned'; detail := r.plan_code; return next;
    exception when others then
      update public.entitlement_provisioning_jobs
         set status = 'failed', attempts = attempts + 1, last_error = sqlerrm, updated_at = now()
       where id = r.id;
      job_id := r.id; outcome := 'failed'; detail := sqlerrm; return next;
    end;
  end loop;
end;
$$;

revoke all on function public.process_entitlement_provisioning(integer) from anon, authenticated;
grant execute on function public.process_entitlement_provisioning(integer) to service_role;

DO $guard$
BEGIN
  IF to_regclass('public.entitlement_provisioning_jobs') IS NULL THEN
    RAISE EXCEPTION 'outbox table missing';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'enqueue_entitlement_provisioning') THEN
    RAISE EXCEPTION 'enqueue trigger missing';
  END IF;
  RAISE NOTICE 'ok: provisioning outbox and worker installed';
END $guard$;
