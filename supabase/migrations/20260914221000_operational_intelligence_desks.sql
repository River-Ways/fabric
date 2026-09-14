-- Operational Intelligence Desks
-- Shared case model for Detention/Demurrage, COI Compliance and Churn Recovery.
-- No demo rows are inserted: desks remain truthful until source data is connected.

create table if not exists public.operational_intelligence_cases (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  desk text not null check (desk in ('port', 'coi', 'churn')),
  signal_type text not null,
  status text not null default 'open' check (status in ('open','acknowledged','in_progress','resolved','dismissed')),
  severity text not null default 'medium' check (severity in ('low','medium','high','critical')),
  title text not null,
  description text,
  amount_at_risk numeric(18,2) not null default 0 check (amount_at_risk >= 0),
  currency text not null default 'NGN',
  owner_user_id uuid references auth.users(id) on delete set null,
  source_type text,
  source_id text,
  due_at timestamptz,
  resolved_at timestamptz,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_oi_cases_business_desk_status on public.operational_intelligence_cases (business_id, desk, status);
create index if not exists idx_oi_cases_business_created on public.operational_intelligence_cases (business_id, created_at desc);
create index if not exists idx_oi_cases_due on public.operational_intelligence_cases (business_id, due_at) where status in ('open','acknowledged','in_progress');

create or replace function public.set_operational_intelligence_cases_updated_at()
returns trigger language plpgsql set search_path = public, pg_temp as $$
begin
  new.updated_at = now();
  if new.status = 'resolved' and old.status <> 'resolved' and new.resolved_at is null then new.resolved_at = now(); end if;
  return new;
end;
$$;

drop trigger if exists trg_oi_cases_updated_at on public.operational_intelligence_cases;
create trigger trg_oi_cases_updated_at before update on public.operational_intelligence_cases for each row execute function public.set_operational_intelligence_cases_updated_at();

alter table public.operational_intelligence_cases enable row level security;
alter table public.operational_intelligence_cases force row level security;

drop policy if exists oi_cases_select on public.operational_intelligence_cases;
create policy oi_cases_select on public.operational_intelligence_cases for select to authenticated using (business_id = (select business_id from public.get_current_staff()));
drop policy if exists oi_cases_insert on public.operational_intelligence_cases;
create policy oi_cases_insert on public.operational_intelligence_cases for insert to authenticated with check (business_id = (select business_id from public.get_current_staff()));
drop policy if exists oi_cases_update on public.operational_intelligence_cases;
create policy oi_cases_update on public.operational_intelligence_cases for update to authenticated using (business_id = (select business_id from public.get_current_staff())) with check (business_id = (select business_id from public.get_current_staff()));
drop policy if exists oi_cases_delete on public.operational_intelligence_cases;
create policy oi_cases_delete on public.operational_intelligence_cases for delete to authenticated using (business_id = (select business_id from public.get_current_staff()));

grant select, insert, update, delete on public.operational_intelligence_cases to authenticated;

-- Event-driven detection. Upstream integrations/domains only need to emit one of
-- these canonical event types through emit_business_event(). The case is created
-- idempotently, so retries never create duplicate operational exceptions.
create or replace function public.handler_operational_intelligence_event(p_event_id uuid)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare
  ev record;
  v_desk text;
  v_signal text;
  v_severity text;
  v_title text;
  v_description text;
  v_amount numeric := 0;
  v_currency text := 'NGN';
  v_due_at timestamptz;
begin
  select * into ev from public.business_events where id = p_event_id;
  if not found then return; end if;

  case ev.event_type
    when 'PortFreeTimeExpiring' then v_desk := 'port'; v_signal := 'Free-time expiry'; v_severity := 'high'; v_title := coalesce(ev.payload->>'title','Port free time is expiring');
    when 'PortEventMismatch' then v_desk := 'port'; v_signal := 'Event mismatch'; v_severity := 'high'; v_title := coalesce(ev.payload->>'title','Port timeline event mismatch detected');
    when 'PortRateAnomaly' then v_desk := 'port'; v_signal := 'Rate anomaly'; v_severity := 'high'; v_title := coalesce(ev.payload->>'title','Port rate anomaly detected');
    when 'PortInvoiceException' then v_desk := 'port'; v_signal := 'Invoice exception'; v_severity := 'critical'; v_title := coalesce(ev.payload->>'title','Port invoice exception detected');
    when 'COIExpiring' then v_desk := 'coi'; v_signal := 'Expiring soon'; v_severity := 'high'; v_title := coalesce(ev.payload->>'title','Certificate of insurance is expiring');
    when 'COIExpired' then v_desk := 'coi'; v_signal := 'Expired'; v_severity := 'critical'; v_title := coalesce(ev.payload->>'title','Certificate of insurance has expired');
    when 'COIMissing' then v_desk := 'coi'; v_signal := 'Missing COI'; v_severity := 'critical'; v_title := coalesce(ev.payload->>'title','Required certificate of insurance is missing');
    when 'CoverageGap' then v_desk := 'coi'; v_signal := 'Coverage gap'; v_severity := 'critical'; v_title := coalesce(ev.payload->>'title','Required insurance coverage gap detected');
    when 'PaymentFailed' then v_desk := 'churn'; v_signal := 'Payment failure'; v_severity := 'high'; v_title := coalesce(ev.payload->>'title','Customer payment failed');
    when 'UsageDeclined' then v_desk := 'churn'; v_signal := 'Usage decline'; v_severity := 'medium'; v_title := coalesce(ev.payload->>'title','Customer usage is declining');
    when 'CustomerDormant' then v_desk := 'churn'; v_signal := 'Dormant account'; v_severity := 'high'; v_title := coalesce(ev.payload->>'title','Customer account has become dormant');
    when 'ContractExpiring' then v_desk := 'churn'; v_signal := 'Contract risk'; v_severity := 'high'; v_title := coalesce(ev.payload->>'title','Customer contract is approaching expiry');
    else return;
  end case;

  v_description := nullif(ev.payload->>'description','');
  begin v_amount := greatest(coalesce((ev.payload->>'amount_at_risk')::numeric, 0), 0); exception when others then v_amount := 0; end;
  v_currency := coalesce(nullif(ev.payload->>'currency',''), 'NGN');
  begin v_due_at := nullif(ev.payload->>'due_at','')::timestamptz; exception when others then v_due_at := null; end;

  if not exists (
    select 1 from public.operational_intelligence_cases c
    where c.business_id = ev.business_id
      and c.desk = v_desk
      and c.signal_type = v_signal
      and c.source_type = ev.entity_type
      and coalesce(c.source_id,'') = coalesce(ev.entity_id::text,'')
      and c.status in ('open','acknowledged','in_progress')
  ) then
    insert into public.operational_intelligence_cases (business_id, desk, signal_type, status, severity, title, description, amount_at_risk, currency, source_type, source_id, due_at, metadata)
    values (ev.business_id, v_desk, v_signal, 'open', v_severity, v_title, v_description, v_amount, v_currency, ev.entity_type, ev.entity_id::text, v_due_at,
      jsonb_build_object('event_id', ev.id, 'event_type', ev.event_type, 'occurred_at', ev.occurred_at));
  end if;
end;
$$;

do $$
declare event_name text;
begin
  foreach event_name in array array['PortFreeTimeExpiring','PortEventMismatch','PortRateAnomaly','PortInvoiceException','COIExpiring','COIExpired','COIMissing','CoverageGap','PaymentFailed','UsageDeclined','CustomerDormant','ContractExpiring'] loop
    insert into public.business_event_handlers (event_type, handler_fn, run_order, description)
    values (event_name, 'handler_operational_intelligence_event', 50, 'Create an operational intelligence case from a business signal')
    on conflict (event_type, handler_fn) do nothing;
  end loop;
end $$;

grant execute on function public.handler_operational_intelligence_event(uuid) to authenticated;
