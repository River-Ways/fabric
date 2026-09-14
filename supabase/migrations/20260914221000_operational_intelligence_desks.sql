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
  source_id uuid,
  due_at timestamptz,
  resolved_at timestamptz,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_oi_cases_business_desk_status
  on public.operational_intelligence_cases (business_id, desk, status);
create index if not exists idx_oi_cases_business_created
  on public.operational_intelligence_cases (business_id, created_at desc);
create index if not exists idx_oi_cases_due
  on public.operational_intelligence_cases (business_id, due_at)
  where status in ('open','acknowledged','in_progress');

create or replace function public.set_operational_intelligence_cases_updated_at()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  new.updated_at = now();
  if new.status = 'resolved' and old.status <> 'resolved' and new.resolved_at is null then
    new.resolved_at = now();
  end if;
  return new;
end;
$$;

drop trigger if exists trg_oi_cases_updated_at on public.operational_intelligence_cases;
create trigger trg_oi_cases_updated_at
before update on public.operational_intelligence_cases
for each row execute function public.set_operational_intelligence_cases_updated_at();

alter table public.operational_intelligence_cases enable row level security;
alter table public.operational_intelligence_cases force row level security;

drop policy if exists oi_cases_select on public.operational_intelligence_cases;
create policy oi_cases_select on public.operational_intelligence_cases
for select to authenticated
using (business_id = (select business_id from public.get_current_staff()));

drop policy if exists oi_cases_insert on public.operational_intelligence_cases;
create policy oi_cases_insert on public.operational_intelligence_cases
for insert to authenticated
with check (business_id = (select business_id from public.get_current_staff()));

drop policy if exists oi_cases_update on public.operational_intelligence_cases;
create policy oi_cases_update on public.operational_intelligence_cases
for update to authenticated
using (business_id = (select business_id from public.get_current_staff()))
with check (business_id = (select business_id from public.get_current_staff()));

drop policy if exists oi_cases_delete on public.operational_intelligence_cases;
create policy oi_cases_delete on public.operational_intelligence_cases
for delete to authenticated
using (business_id = (select business_id from public.get_current_staff()));

grant select, insert, update, delete on public.operational_intelligence_cases to authenticated;

do $$
begin
  if to_regclass('public.business_events') is not null then
    execute 'comment on table public.operational_intelligence_cases is ''Operational intelligence exception queue; source records remain authoritative and are referenced by source_type/source_id.''';
  end if;
end $$;
