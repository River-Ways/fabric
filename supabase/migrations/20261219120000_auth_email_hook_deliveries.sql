-- Idempotency ledger for the Supabase auth "send email" hook.
--
-- GoTrue retries a hook call when the receiver does not answer 200. Without a
-- record of what was already delivered, a retry sends the user a second copy of
-- the same confirmation or recovery email. The webhook id is stable across
-- retries, so (webhook id, recipient) is the natural idempotency key — a secure
-- email change legitimately sends two messages, one per recipient.
--
-- Service-role only: the receiver writes it, no client ever reads it.

create table if not exists public.auth_email_hook_deliveries (
  webhook_id text not null,
  recipient text not null,
  action_type text,
  status text not null default 'claimed',
  provider_message_id text,
  attempts integer not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (webhook_id, recipient)
);

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.auth_email_hook_deliveries'::regclass
      and conname = 'auth_email_hook_deliveries_status_check'
  ) then
    alter table public.auth_email_hook_deliveries
      add constraint auth_email_hook_deliveries_status_check
      check (status in ('claimed', 'sent', 'failed'));
  end if;
end $$;

alter table public.auth_email_hook_deliveries enable row level security;

revoke all on public.auth_email_hook_deliveries from anon;
revoke all on public.auth_email_hook_deliveries from authenticated;

comment on table public.auth_email_hook_deliveries is
  'Idempotency ledger for the Supabase auth send-email hook. Service-role only.';

-- Atomic claim: one round trip, so two concurrent retries cannot both send.
-- A failed attempt is retryable; a claim older than 10 minutes is reclaimable so
-- a receiver that died mid-send does not block that address forever.
create or replace function public.claim_auth_email_hook_delivery(
  p_webhook_id text,
  p_recipient text,
  p_action_type text default null
) returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_updated integer;
begin
  insert into public.auth_email_hook_deliveries (webhook_id, recipient, action_type, status)
  values (p_webhook_id, p_recipient, p_action_type, 'claimed')
  on conflict (webhook_id, recipient) do nothing;

  if found then
    return 'claimed';
  end if;

  update public.auth_email_hook_deliveries
     set status = 'claimed',
         attempts = attempts + 1,
         updated_at = now()
   where webhook_id = p_webhook_id
     and recipient = p_recipient
     and (status = 'failed'
          or (status = 'claimed' and updated_at < now() - interval '10 minutes'));

  get diagnostics v_updated = row_count;
  if v_updated > 0 then
    return 'claimed';
  end if;

  return 'duplicate';
end;
$$;

-- Functions are executable by PUBLIC by default, so revoking from anon and
-- authenticated alone leaves the default grant in place. PUBLIC must go first.
revoke all on function public.claim_auth_email_hook_delivery(text, text, text) from public;

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on function public.claim_auth_email_hook_delivery(text, text, text) from anon';
  end if;
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'revoke all on function public.claim_auth_email_hook_delivery(text, text, text) from authenticated';
  end if;
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    execute 'grant execute on function public.claim_auth_email_hook_delivery(text, text, text) to service_role';
  end if;
end $$;

comment on function public.claim_auth_email_hook_delivery(text, text, text) is
  'Atomic delivery claim for the auth send-email hook: claimed | duplicate.';

-- Operator visibility. A ledger write can fail after the provider accepted the
-- message; the receiver then answers 200 with ledgerWrite:'failed' and the row
-- stays 'claimed'. That condition is invisible in the function log alone, so it
-- is queryable here. Aggregates only: no recipient addresses.
create or replace view public.auth_email_hook_delivery_health as
select
  status,
  count(*) as deliveries,
  count(*) filter (where status = 'claimed' and updated_at < now() - interval '10 minutes') as stale_claims,
  max(attempts) as max_attempts,
  min(created_at) as oldest_created_at,
  max(updated_at) as latest_activity_at
from public.auth_email_hook_deliveries
group by status;

revoke all on public.auth_email_hook_delivery_health from public;

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on public.auth_email_hook_delivery_health from anon';
  end if;
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'revoke all on public.auth_email_hook_delivery_health from authenticated';
  end if;
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    execute 'grant select on public.auth_email_hook_delivery_health to service_role';
  end if;
end $$;

comment on view public.auth_email_hook_delivery_health is
  'Operator view: auth hook delivery counts, failed writes and stale claims. Aggregates only.';
