-- Canonical event contract catalog for Business OS journey verification.
-- business_events is an event log; it must not be used as the existence catalogue.
create table if not exists public.business_os_event_contracts (
  id uuid primary key default gen_random_uuid(),
  event_type text not null unique,
  description text,
  source_kind text not null default 'canonical'
    check (source_kind in ('canonical','ai','integration','custom')),
  emitted_by text[] not null default '{}',
  enabled boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.business_os_event_contracts enable row level security;

drop policy if exists "authenticated can read Business OS event contracts" on public.business_os_event_contracts;
create policy "authenticated can read Business OS event contracts"
  on public.business_os_event_contracts
  for select to authenticated
  using (true);

grant select on public.business_os_event_contracts to authenticated;

insert into public.business_os_event_contracts (event_type, description, source_kind, emitted_by)
values
  ('DealWon','CRM deal reaches won/closed-won state','canonical',array['deal stage trigger','demand transition']),
  ('DealLost','CRM deal reaches lost/closed-lost state','canonical',array['deal stage trigger']),
  ('InvoiceOverdue','Invoice becomes overdue','canonical',array['invoice status trigger']),
  ('PaymentReceived','Successful payment is recorded','canonical',array['payment trigger']),
  ('TaskCompleted','Task reaches completed state','canonical',array['task completion trigger']),
  ('ProjectDelayed','Active project passes its due date','canonical',array['project delay trigger']),
  ('InventoryLow','Stock reaches or falls below reorder point','canonical',array['inventory trigger']),
  ('EmployeeJoined','Staff member is created/activated','canonical',array['staff trigger']),
  ('EmployeeExited','Staff member exits','canonical',array['staff exit trigger']),
  ('CampaignConverted','Campaign attribution converts to a business outcome','canonical',array['campaign handler']),
  ('ContractExpiring','Contract reaches configured expiry horizon','canonical',array['contract handler']),
  ('PayrollDue','Payroll becomes due for processing','canonical',array['payroll handler']),
  ('TaskOverdue','Task passes its due date without completion','canonical',array['task handler'])
on conflict (event_type) do update set
  description = excluded.description,
  source_kind = excluded.source_kind,
  emitted_by = excluded.emitted_by,
  enabled = true,
  updated_at = now();

comment on table public.business_os_event_contracts is
  'Canonical event contract catalogue. Do not infer event capability from rows in business_events, which is an occurrence log.';

create or replace view public.business_os_journey_contract_status
with (security_invoker = true)
as
select
  jc.journey_key,
  jc.name,
  jc.entry_component,
  jc.verification_level,
  jc.enabled,
  coalesce((select count(*) from unnest(jc.required_tables) t(target)
    where to_regclass('public.' || target) is not null),0)::int as tables_present,
  coalesce(cardinality(jc.required_tables),0)::int as tables_required,
  coalesce((select count(*) from unnest(jc.required_functions) f(target)
    where exists (
      select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
      where n.nspname='public' and p.proname=split_part(target,'(',1)
    )),0)::int as functions_present,
  coalesce(cardinality(jc.required_functions),0)::int as functions_required,
  coalesce((select count(*) from unnest(jc.required_events) e(event_type)
    where exists (
      select 1 from public.business_os_event_contracts ec
      where ec.event_type=e.event_type and ec.enabled)),0)::int as events_present,
  coalesce(cardinality(jc.required_events),0)::int as events_required,
  coalesce((select count(*) from unnest(jc.required_routes)),0)::int as routes_required,
  coalesce((select count(*) from unnest(jc.required_effects)),0)::int as effects_required,
  (
    coalesce((select count(*) from unnest(jc.required_tables) t(target)
      where to_regclass('public.' || target) is not null),0) = coalesce(cardinality(jc.required_tables),0)
    and coalesce((select count(*) from unnest(jc.required_functions) f(target)
      where exists (
        select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
        where n.nspname='public' and p.proname=split_part(target,'(',1)
      )),0) = coalesce(cardinality(jc.required_functions),0)
    and coalesce((select count(*) from unnest(jc.required_events) e(event_type)
      where exists (
        select 1 from public.business_os_event_contracts ec
        where ec.event_type=e.event_type and ec.enabled)),0) = coalesce(cardinality(jc.required_events),0)
  ) as structural_contract_complete,
  now() as checked_at
from public.business_os_journey_contracts jc;

comment on view public.business_os_journey_contract_status is
  'Structural Business OS journey status. Event presence is checked against the canonical event contract catalogue, not event occurrence history.';
