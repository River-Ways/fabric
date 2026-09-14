create table if not exists public.sarah_specialist_runs (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  requester_id uuid not null references auth.users(id) on delete cascade,
  run_id text not null,
  specialist text not null,
  objective text not null,
  status text not null check (status in ('verified','partially_verified','blocked')),
  answer text not null,
  claims jsonb not null default '[]'::jsonb,
  evidence jsonb not null default '[]'::jsonb,
  limitations jsonb not null default '[]'::jsonb,
  verification text not null,
  created_at timestamptz not null default now()
);
create index if not exists sarah_specialist_runs_business_created_idx on public.sarah_specialist_runs(business_id, created_at desc);
alter table public.sarah_specialist_runs enable row level security;
drop policy if exists sarah_specialist_runs_select on public.sarah_specialist_runs;
create policy sarah_specialist_runs_select on public.sarah_specialist_runs for select using (exists (select 1 from public.staff s where s.business_id = sarah_specialist_runs.business_id and s.user_id = auth.uid() and s.is_active = true));
revoke all on public.sarah_specialist_runs from anon;
revoke all on public.sarah_specialist_runs from authenticated;
grant select on public.sarah_specialist_runs to authenticated;
