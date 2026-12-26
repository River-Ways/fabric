-- Avenize corporate Growth OS.
-- Separate from tenant-scoped Growth Center / Marketing module data.
-- Only platform admins can access these records. No customer contacts, tenant
-- records, social tokens, email audiences or publishing credentials are stored.

begin;

create table if not exists public.platform_growth_campaigns (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 3 and 160),
  objective text not null check (char_length(btrim(objective)) between 3 and 2000),
  audience text,
  geography text not null default 'Global',
  status text not null default 'draft'
    check (status in ('draft','planned','active','paused','completed','archived')),
  budget_amount numeric(14,2) check (budget_amount is null or budget_amount >= 0),
  budget_currency text not null default 'USD'
    check (budget_currency ~ '^[A-Z]{3}$'),
  starts_on date,
  ends_on date,
  created_by uuid not null references auth.users(id) on delete restrict,
  updated_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_on is null or starts_on is null or ends_on >= starts_on)
);

create index if not exists platform_growth_campaigns_status_updated_idx
  on public.platform_growth_campaigns (status, updated_at desc);
create index if not exists platform_growth_campaigns_created_idx
  on public.platform_growth_campaigns (created_at desc);

create table if not exists public.platform_growth_assets (
  id uuid primary key default gen_random_uuid(),
  campaign_id uuid not null references public.platform_growth_campaigns(id) on delete cascade,
  channel text not null check (channel in (
    'seo','website','linkedin','instagram','youtube','facebook',
    'community','email','partner','press','other'
  )),
  asset_type text not null check (asset_type in (
    'article','landing_page','social_post','carousel','video_script',
    'email','partner_brief','community_reply','research','other'
  )),
  title text not null check (char_length(btrim(title)) between 3 and 200),
  body text not null default '',
  destination_url text,
  status text not null default 'draft'
    check (status in ('draft','in_review','approved','archived')),
  scheduled_for timestamptz,
  created_by uuid not null references auth.users(id) on delete restrict,
  updated_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (
    destination_url is null
    or (
      destination_url ~ '^https://(www\.)?avenize\.com(/|$|\?)'
      or destination_url ~ '^https://app\.avenize\.com(/|$|\?)'
    )
  )
);

create index if not exists platform_growth_assets_campaign_status_idx
  on public.platform_growth_assets (campaign_id, status, updated_at desc);
create index if not exists platform_growth_assets_channel_idx
  on public.platform_growth_assets (channel, created_at desc);

alter table public.platform_growth_campaigns enable row level security;
alter table public.platform_growth_assets enable row level security;

drop policy if exists platform_growth_campaigns_platform_admin_all
  on public.platform_growth_campaigns;
drop policy if exists platform_growth_campaigns_select
  on public.platform_growth_campaigns;
drop policy if exists platform_growth_campaigns_insert
  on public.platform_growth_campaigns;
drop policy if exists platform_growth_campaigns_update
  on public.platform_growth_campaigns;
drop policy if exists platform_growth_campaigns_delete
  on public.platform_growth_campaigns;
create policy platform_growth_campaigns_select
  on public.platform_growth_campaigns for select to authenticated
  using (public.is_platform_admin());
create policy platform_growth_campaigns_insert
  on public.platform_growth_campaigns for insert to authenticated
  with check (public.is_platform_admin() and created_by = auth.uid());
create policy platform_growth_campaigns_update
  on public.platform_growth_campaigns for update to authenticated
  using (public.is_platform_admin())
  with check (public.is_platform_admin());
create policy platform_growth_campaigns_delete
  on public.platform_growth_campaigns for delete to authenticated
  using (public.is_platform_admin());

drop policy if exists platform_growth_assets_platform_admin_all
  on public.platform_growth_assets;
drop policy if exists platform_growth_assets_select
  on public.platform_growth_assets;
drop policy if exists platform_growth_assets_insert
  on public.platform_growth_assets;
drop policy if exists platform_growth_assets_update
  on public.platform_growth_assets;
drop policy if exists platform_growth_assets_delete
  on public.platform_growth_assets;
create policy platform_growth_assets_select
  on public.platform_growth_assets for select to authenticated
  using (public.is_platform_admin());
create policy platform_growth_assets_insert
  on public.platform_growth_assets for insert to authenticated
  with check (public.is_platform_admin() and created_by = auth.uid());
create policy platform_growth_assets_update
  on public.platform_growth_assets for update to authenticated
  using (public.is_platform_admin())
  with check (public.is_platform_admin());
create policy platform_growth_assets_delete
  on public.platform_growth_assets for delete to authenticated
  using (public.is_platform_admin());

create or replace function public.prevent_platform_growth_creator_change()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $function$
begin
  if new.created_by is distinct from old.created_by then
    raise exception 'created_by is immutable' using errcode = '42501';
  end if;
  return new;
end;
$function$;

drop trigger if exists platform_growth_campaigns_creator_immutable
  on public.platform_growth_campaigns;
create trigger platform_growth_campaigns_creator_immutable
  before update on public.platform_growth_campaigns
  for each row execute function public.prevent_platform_growth_creator_change();

drop trigger if exists platform_growth_assets_creator_immutable
  on public.platform_growth_assets;
create trigger platform_growth_assets_creator_immutable
  before update on public.platform_growth_assets
  for each row execute function public.prevent_platform_growth_creator_change();

revoke all on table public.platform_growth_campaigns from public, anon;
revoke all on table public.platform_growth_assets from public, anon;
grant select, insert, update, delete on table public.platform_growth_campaigns to authenticated;
grant select, insert, update, delete on table public.platform_growth_assets to authenticated;

create or replace function public.platform_growth_workspace_access()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select coalesce(public.is_platform_admin(), false);
$function$;

revoke all on function public.platform_growth_workspace_access() from public, anon;
grant execute on function public.platform_growth_workspace_access() to authenticated;

create or replace function public.set_platform_growth_updated_at()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $function$
begin
  new.updated_at := now();
  new.updated_by := auth.uid();
  return new;
end;
$function$;

drop trigger if exists platform_growth_campaigns_updated_at
  on public.platform_growth_campaigns;
create trigger platform_growth_campaigns_updated_at
  before update on public.platform_growth_campaigns
  for each row execute function public.set_platform_growth_updated_at();

drop trigger if exists platform_growth_assets_updated_at
  on public.platform_growth_assets;
create trigger platform_growth_assets_updated_at
  before update on public.platform_growth_assets
  for each row execute function public.set_platform_growth_updated_at();

comment on table public.platform_growth_campaigns is
  'Avenize corporate acquisition campaigns. Platform-admin-only; never tenant business data.';
comment on table public.platform_growth_assets is
  'Avenize corporate campaign assets and review states. Does not publish or send content.';
comment on function public.platform_growth_workspace_access() is
  'Explicit server-side access check for the Avenize corporate Growth OS.';

commit;
