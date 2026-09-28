-- Market Voice Intelligence closeout
-- Gives business owners one evidence-first surface for:
-- 1) internal demand signals from the CRM lead stream, and
-- 2) externally observed market statements with mandatory provenance.
--
-- External observations are deliberately recorded, not invented or scraped.
-- This keeps the §22 anti-fabrication contract intact while making the
-- "what is the market saying?" workflow operational today.

create table if not exists public.market_voice_observations (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  signal_type text not null check (signal_type in ('demand','pricing','competition','customer_voice','trend','regulatory')),
  direction text not null default 'neutral' check (direction in ('rising','falling','mixed','neutral')),
  headline text not null,
  observation text not null,
  geography text,
  industry text,
  source text not null,
  source_url text not null,
  observed_on date not null,
  confidence numeric(4,3) check (confidence is null or (confidence >= 0 and confidence <= 1)),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.market_voice_observations enable row level security;

drop policy if exists "market voice observations visible to authorized users" on public.market_voice_observations;
create policy "market voice observations visible to authorized users"
on public.market_voice_observations
for select to authenticated
using ((select private.can_access_business(business_id)));

drop policy if exists "market voice observations writable by authorized users" on public.market_voice_observations;
create policy "market voice observations writable by authorized users"
on public.market_voice_observations
for all to authenticated
using ((select private.can_access_business(business_id)))
with check ((select private.can_access_business(business_id)));

grant select, insert, update, delete on public.market_voice_observations to authenticated;
revoke all on public.market_voice_observations from anon;

create index if not exists market_voice_observations_business_date_idx
on public.market_voice_observations (business_id, observed_on desc);

create index if not exists market_voice_observations_signal_idx
on public.market_voice_observations (business_id, signal_type, direction);

create or replace function public.market_voice_overview(
  p_business_id uuid,
  p_days integer default 90
)
returns jsonb
language plpgsql
stable
security invoker
as $$
declare
  v_from date := current_date - greatest(1, least(coalesce(p_days, 90), 3650));
  v_internal jsonb;
  v_external jsonb;
begin
  if not (select private.can_access_business(p_business_id)) then
    raise exception 'Not authorized';
  end if;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.leads desc), '[]'::jsonb)
  into v_internal
  from (
    select
      coalesce(nullif(trim(source), ''), 'Unattributed') as channel,
      count(*)::integer as leads,
      count(*) filter (where status = 'converted')::integer as converted,
      round(
        (count(*) filter (where status = 'converted'))::numeric /
        nullif(count(*), 0), 3
      ) as conversion_rate
    from public.leads
    where business_id = p_business_id
      and created_at::date >= v_from
    group by coalesce(nullif(trim(source), ''), 'Unattributed')
  ) x;

  select coalesce(jsonb_agg(to_jsonb(o) order by o.observed_on desc, o.created_at desc), '[]'::jsonb)
  into v_external
  from (
    select id, signal_type, direction, headline, observation,
           geography, industry, source, source_url, observed_on, confidence
    from public.market_voice_observations
    where business_id = p_business_id
      and observed_on >= v_from
    limit 100
  ) o;

  return jsonb_build_object(
    'business_id', p_business_id,
    'period_start', v_from,
    'period_end', current_date,
    'internal_channels', v_internal,
    'external_observations', v_external,
    'external_observations_are_recorded', true,
    'note', 'Internal signals are computed from recorded CRM leads. External market statements are recorded observations and retain source, URL and date; Avenize does not invent missing market data.'
  );
end;
$$;

grant execute on function public.market_voice_overview(uuid, integer) to authenticated;

comment on table public.market_voice_observations is
  'Evidence-backed external market observations. Source, URL and observation date are mandatory.';
comment on function public.market_voice_overview(uuid, integer) is
  'Evidence-first market voice overview: internal CRM demand channels plus recorded external observations.';
