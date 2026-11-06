-- Social publishing foundation: isolate provider credentials from the browser API.
-- This migration is intentionally additive/idempotent and is not applied to production here.

create schema if not exists social_private;
revoke all on schema social_private from public, anon, authenticated;
grant usage on schema social_private to service_role;

create table if not exists social_private.social_integration_secrets (
  integration_id uuid primary key references public.social_integrations(id) on delete cascade,
  business_id uuid not null references public.businesses(id) on delete cascade,
  access_token_ciphertext text,
  refresh_token_ciphertext text,
  token_expires_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

revoke all on social_private.social_integration_secrets from public, anon, authenticated;
grant select, insert, update, delete on social_private.social_integration_secrets to service_role;

-- Preserve any previously stored ciphertext before removing secret-bearing
-- columns from the PostgREST-exposed table.
insert into social_private.social_integration_secrets (
  integration_id, business_id, access_token_ciphertext, refresh_token_ciphertext,
  token_expires_at, created_at, updated_at
)
select id, business_id, access_token_encrypted, refresh_token_encrypted,
       token_expires_at, coalesce(created_at, now()), coalesce(updated_at, now())
from public.social_integrations
where access_token_encrypted is not null
   or refresh_token_encrypted is not null
on conflict (integration_id) do update
set business_id = excluded.business_id,
    access_token_ciphertext = excluded.access_token_ciphertext,
    refresh_token_ciphertext = excluded.refresh_token_ciphertext,
    token_expires_at = excluded.token_expires_at,
    updated_at = now();

alter table public.social_integrations
  drop column if exists access_token_encrypted,
  drop column if exists refresh_token_encrypted;

-- Browser clients may read connection metadata, never credentials. Only
-- business owners/admins can manage connection metadata; Edge Functions use
-- the service role and the private credential store.
drop policy if exists "Users can view own business social integrations" on public.social_integrations;
drop policy if exists "Users can manage own business social integrations" on public.social_integrations;
drop policy if exists social_integrations_business_staff_select on public.social_integrations;
drop policy if exists social_integrations_business_admin_insert on public.social_integrations;
drop policy if exists social_integrations_business_admin_update on public.social_integrations;
drop policy if exists social_integrations_business_admin_delete on public.social_integrations;
create policy social_integrations_business_staff_select
  on public.social_integrations for select
  to authenticated
  using (
    exists (
      select 1 from public.staff s
      where s.user_id = auth.uid()
        and s.business_id = social_integrations.business_id
    )
  );
create policy social_integrations_business_admin_insert
  on public.social_integrations for insert
  to authenticated
  with check (
    exists (
      select 1 from public.staff s
      where s.user_id = auth.uid()
        and s.business_id = social_integrations.business_id
        and s.role in ('owner', 'admin')
    )
  );
create policy social_integrations_business_admin_update
  on public.social_integrations for update
  to authenticated
  using (
    exists (
      select 1 from public.staff s
      where s.user_id = auth.uid()
        and s.business_id = social_integrations.business_id
        and s.role in ('owner', 'admin')
    )
  )
  with check (
    exists (
      select 1 from public.staff s
      where s.user_id = auth.uid()
        and s.business_id = social_integrations.business_id
        and s.role in ('owner', 'admin')
    )
  );
create policy social_integrations_business_admin_delete
  on public.social_integrations for delete
  to authenticated
  using (
    exists (
      select 1 from public.staff s
      where s.user_id = auth.uid()
        and s.business_id = social_integrations.business_id
        and s.role in ('owner', 'admin')
    )
  );

create or replace function public.social_get_integration_secret(p_integration_id uuid)
returns table (
  integration_id uuid,
  business_id uuid,
  platform text,
  account_id text,
  access_token_ciphertext text,
  refresh_token_ciphertext text,
  token_expires_at timestamptz
)
language sql
security definer
set search_path = pg_catalog, public, social_private
as $$
  select i.id, i.business_id, i.platform, i.account_id,
         s.access_token_ciphertext, s.refresh_token_ciphertext, s.token_expires_at
  from public.social_integrations i
  join social_private.social_integration_secrets s on s.integration_id = i.id
  where i.id = p_integration_id and i.connected = true;
$$;

revoke all on function public.social_get_integration_secret(uuid) from public, anon, authenticated;
grant execute on function public.social_get_integration_secret(uuid) to service_role;

create or replace function public.social_store_integration_secret(
  p_integration_id uuid,
  p_access_token_ciphertext text,
  p_refresh_token_ciphertext text default null,
  p_token_expires_at timestamptz default null
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, social_private
as $$
declare
  v_business_id uuid;
begin
  if p_access_token_ciphertext is null or length(p_access_token_ciphertext) < 20 then
    raise exception 'Invalid encrypted access token';
  end if;

  select business_id into v_business_id
  from public.social_integrations
  where id = p_integration_id;

  if v_business_id is null then
    raise exception 'Social integration not found';
  end if;

  insert into social_private.social_integration_secrets (
    integration_id, business_id, access_token_ciphertext,
    refresh_token_ciphertext, token_expires_at, updated_at
  ) values (
    p_integration_id, v_business_id, p_access_token_ciphertext,
    p_refresh_token_ciphertext, p_token_expires_at, now()
  )
  on conflict (integration_id) do update
  set business_id = excluded.business_id,
      access_token_ciphertext = excluded.access_token_ciphertext,
      refresh_token_ciphertext = excluded.refresh_token_ciphertext,
      token_expires_at = excluded.token_expires_at,
      updated_at = now();
end;
$$;

revoke all on function public.social_store_integration_secret(uuid, text, text, timestamptz) from public, anon, authenticated;
grant execute on function public.social_store_integration_secret(uuid, text, text, timestamptz) to service_role;

-- The publisher uses an explicit in-flight state to prevent concurrent
-- requests from publishing the same post twice.
alter table public.social_posts add column if not exists external_post_id text;
alter table public.social_posts add column if not exists publish_error text;
alter table public.social_posts add column if not exists attempt_count integer not null default 0;

do $$
declare
  v_constraint record;
begin
  for v_constraint in
    select conname
    from pg_constraint
    where conrelid = 'public.social_posts'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%status%'
  loop
    execute format('alter table public.social_posts drop constraint %I', v_constraint.conname);
  end loop;
end;
$$;

alter table public.social_posts
  add constraint social_posts_status_check
  check (status in ('draft', 'scheduled', 'publishing', 'published', 'failed', 'review_required'));

create index if not exists idx_social_posts_due
  on public.social_posts (scheduled_at)
  where status = 'scheduled';

comment on table social_private.social_integration_secrets is
  'Server-only encrypted OAuth credentials. Never expose through PostgREST browser roles.';


-- One-time, user-bound OAuth state. Only server-side Edge Functions may use it.
create table if not exists social_private.social_oauth_states (
  state_hash text primary key,
  user_id uuid not null,
  business_id uuid not null references public.businesses(id) on delete cascade,
  expires_at timestamptz not null,
  consumed_at timestamptz,
  created_at timestamptz not null default now(),
  constraint social_oauth_state_hash_check check (state_hash ~ '^[a-f0-9]{64}$')
);
revoke all on social_private.social_oauth_states from public, anon, authenticated;
grant select, insert, update, delete on social_private.social_oauth_states to service_role;

create or replace function public.social_create_oauth_state(
  p_state_hash text,
  p_user_id uuid,
  p_business_id uuid,
  p_expires_at timestamptz
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, social_private
as $$
begin
  if p_state_hash !~ '^[a-f0-9]{64}$'
     or p_expires_at <= now()
     or p_expires_at > now() + interval '15 minutes' then
    raise exception 'Invalid OAuth state request';
  end if;

  insert into social_private.social_oauth_states (state_hash, user_id, business_id, expires_at)
  values (p_state_hash, p_user_id, p_business_id, p_expires_at);
end;
$$;
revoke all on function public.social_create_oauth_state(text, uuid, uuid, timestamptz) from public, anon, authenticated;
grant execute on function public.social_create_oauth_state(text, uuid, uuid, timestamptz) to service_role;

create or replace function public.social_consume_oauth_state(p_state_hash text)
returns table (user_id uuid, business_id uuid)
language sql
security definer
set search_path = pg_catalog, public, social_private
as $$
  update social_private.social_oauth_states as state_row
  set consumed_at = now()
  where state_row.state_hash = p_state_hash
    and state_row.consumed_at is null
    and state_row.expires_at > now()
  returning state_row.user_id, state_row.business_id;
$$;
revoke all on function public.social_consume_oauth_state(text) from public, anon, authenticated;
grant execute on function public.social_consume_oauth_state(text) to service_role;


-- Supabase-only scheduler. The worker and publisher independently verify the
-- same high-entropy secret; no service-role credential is embedded in SQL.
do $$
begin
  if to_regclass('cron.job') is null
     or to_regclass('vault.decrypted_secrets') is null
     or to_regclass('net.http_post') is null then
    return;
  end if;

  begin
    perform cron.unschedule('avenize-social-publish-due');
  exception when others then
    null;
  end;

  perform cron.schedule(
    'avenize-social-publish-due',
    '* * * * *',
    $job$
      select net.http_post(
        url := 'https://kgsgqvatyleetyquffya.supabase.co/functions/v1/social-publish-due',
        headers := jsonb_build_object(
          'Content-Type', 'application/json',
          'x-social-cron-secret',
          (select decrypted_secret from vault.decrypted_secrets where name = 'social_publish_cron_secret' limit 1)
        ),
        body := jsonb_build_object('source', 'supabase-cron', 'scheduled_at', now()),
        timeout_milliseconds := 60000
      );
    $job$
  );
exception when others then
  raise notice 'Avenize social publishing cron was not scheduled: %', SQLERRM;
end $$;
